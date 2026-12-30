// Tests are small programs that check the app for us. Most of ours only do sums, but the one in
// this file is a dress rehearsal: it opens a real window in TextEdit, the simple text app that
// comes with every Mac, resizes it and checks that it really changed.
//
// Windows jump around on the screen while it runs, so it is switched off unless you ask for it.

import AppKit
import XCTest

// Lets the test see inside the app.
@testable import Resize_Windows

/// Resizes a real TextEdit window. Needs a desktop session and Accessibility access for Resize
/// Windows, so it only runs when LIVE_WINDOW_TESTS is 1. See CONTRIBUTING.md.
final class LiveWindowTests: XCTestCase {
    /// Can the app find a real window and give it the sizes we ask for?
    ///
    /// "async" means that this can wait for slow things, and "throws" means that it can fail
    /// halfway. Where you see "try", something might fail. Where you see "await", it might wait.
    func testListsAndResizesARealWindow() async throws {
        // Step 1: check that we may run at all.
        // Unless someone switched this test on, skip it. Skipping isn't failing.
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["LIVE_WINDOW_TESTS"] == "1",
            "Set LIVE_WINDOW_TESTS=1 to run this test")

        // Without this permission, macOS doesn't let us touch other apps' windows.
        XCTAssertTrue(AccessibilityPermission.isGranted, "No Accessibility access")

        // Step 2: make a small text file to open. A UUID is a long random code, so the file's
        // name can't be the same as any other file's.
        let title = "resize-windows-\(UUID().uuidString).txt"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(title)
        try "Resize me".write(to: file, atomically: true, encoding: .utf8)

        // "defer" means: do this at the very end, whatever happens. Here: throw the file away.
        defer { try? FileManager.default.removeItem(at: file) }

        // Step 3: open the file in TextEdit. First remember whether TextEdit was already open.
        let textEditID = "com.apple.TextEdit"
        let wasRunning = !NSRunningApplication.runningApplications(
            withBundleIdentifier: textEditID).isEmpty
        let textEdit = try await NSWorkspace.shared.open(
            [file],
            withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
            configuration: NSWorkspace.OpenConfiguration())

        // At the end, quit TextEdit, but only if we were the ones who opened it.
        defer { if !wasRunning { textEdit.terminate() } }

        // Step 4: find the window. TextEdit needs a moment to open it, so look up to 60 times,
        // with half a second in between, and stop as soon as it is there.
        // A nanosecond is a billionth of a second, so 500 million of them make half a second.
        let manager = AccessibilityWindowManager()
        var window: WindowInfo?

        for _ in 0..<60 where window == nil {
            try await Task.sleep(nanoseconds: 500_000_000)
            window = await manager.listWindows().first { $0.title.hasPrefix("resize-windows-") }
        }

        // "Unwrap" means: there must be a window here. If there is nothing, the test fails.
        let found = try XCTUnwrap(window, "TextEdit's window was not listed")
        XCTAssertTrue(found.isResizable)

        // Step 5: try three sizes. The last one isn't in the app's lists, to check that a custom
        // size works too.
        let targets = [
            CGSize(width: 800, height: 600), CGSize(width: 640, height: 480),
            CGSize(width: 777, height: 555),
        ]

        let displays = await Self.displays()

        for target in targets {
            // Resize the window. Did the app say that it got the size we asked for?
            let actual = try await manager.resize(found.id, to: target, centered: true)
            XCTAssertEqual(actual, target)

            // Look at all the windows again. Is it still the same window, with the new size?
            let rescanned = await manager.listWindows().first { $0.id == found.id }
            XCTAssertEqual(rescanned?.size, target, "The id should survive a new scan")

            // Where is the window really?
            let frame = try XCTUnwrap(
                Self.frame(ofWindowSized: target, processID: textEdit.processIdentifier),
                "TextEdit's window is not on screen at \(target)")

            // Which display is it on? We need the free space there, without menu bar and Dock.
            let display = try XCTUnwrap(
                ScreenGeometry.display(for: frame, in: displays)?.visibleFrame)

            // The middle of the window must be the middle of the display, give or take 2 points.
            XCTAssertEqual(frame.midX, display.midX, accuracy: 2, "Not centered at \(target)")
            XCTAssertEqual(frame.midY, display.midY, accuracy: 2, "Not centered at \(target)")
        }

        // Step 6: put the window in an exact place, the way LayoutKeeper does when a monitor is
        // connected or disconnected. We pick a spot a little below and to the right of the corner.
        let corner = try XCTUnwrap(displays.first?.visibleFrame.origin)
        let place = CGRect(x: corner.x + 40, y: corner.y + 30, width: 700, height: 500)
        let result = try await manager.move(found.id, to: place)
        XCTAssertEqual(result, place)

        // Ask the window server where it really is. It can be a moment behind, so look up to 20
        // times, with a twentieth of a second in between, and stop as soon as it is right.
        var shown: CGRect?

        for _ in 0..<20 where shown != place {
            try await Task.sleep(nanoseconds: 50_000_000)
            shown = Self.frame(ofWindowSized: place.size, processID: textEdit.processIdentifier)
        }

        XCTAssertEqual(shown, place)
    }

    /// Finds out where a window of this size really is, or nil ("nothing") if there isn't one.
    /// Asks the window server, the part of macOS that draws all windows, instead of the app's own
    /// code. Otherwise the app would be marking its own homework.
    ///
    /// The processID is the number macOS gives to every running app. Here it is TextEdit's.
    private static func frame(ofWindowSized size: CGSize, processID: pid_t) -> CGRect? {
        // Get a list of everything that is on the screen right now.
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
        let windows = list as? [[String: Any]] ?? []

        // Pass that list through a few steps, like a row of sieves. "$0" is the item being
        // looked at.
        return windows.lazy

            // Keep only the windows that belong to TextEdit.
            .filter { $0[kCGWindowOwnerPID as String] as? pid_t == processID }

            // From each one, take only where it is and how big it is.
            .compactMap { $0[kCGWindowBounds as String] as? NSDictionary }
            .compactMap { CGRect(dictionaryRepresentation: $0) }

            // Take the first one that has the size we are looking for.
            .first { $0.size == size }
    }

    /// Every display that is connected: all of it, and the part without the menu bar and the Dock.
    /// "@MainActor" means that this runs in the part of the app that deals with the screen,
    /// because macOS only answers questions about displays there.
    @MainActor
    private static func displays() -> [Display] {
        // The first display in the list is the main one, and all the others are measured from it.
        guard let primary = NSScreen.screens.first else { return [] }

        // "map" does the same thing to every item in a list. Here it turns each one over, because
        // macOS measures displays from the bottom up. See ScreenGeometry.swift.
        return NSScreen.screens.map {
            Display(
                frame: ScreenGeometry.flipped($0.frame, primaryDisplayHeight: primary.frame.height),
                visibleFrame: ScreenGeometry.flipped(
                    $0.visibleFrame, primaryDisplayHeight: primary.frame.height))
        }
    }
}
