import AppKit
import XCTest

@testable import Resize_Windows

/// Resizes a real TextEdit window. Needs a desktop session and Accessibility access for Resize
/// Windows, so it only runs when LIVE_WINDOW_TESTS is 1. See CONTRIBUTING.md.
final class LiveWindowTests: XCTestCase {
    func testListsAndResizesARealWindow() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["LIVE_WINDOW_TESTS"] == "1",
            "Set LIVE_WINDOW_TESTS=1 to run this test")
        XCTAssertTrue(AccessibilityPermission.isGranted, "No Accessibility access")

        let title = "resize-windows-\(UUID().uuidString).txt"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(title)
        try "Resize me".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let textEditID = "com.apple.TextEdit"
        let wasRunning = !NSRunningApplication.runningApplications(
            withBundleIdentifier: textEditID).isEmpty
        let textEdit = try await NSWorkspace.shared.open(
            [file],
            withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
            configuration: NSWorkspace.OpenConfiguration())

        defer { if !wasRunning { textEdit.terminate() } }

        let manager = AccessibilityWindowManager()
        var window: WindowInfo?
        for _ in 0..<60 where window == nil {
            try await Task.sleep(nanoseconds: 500_000_000)
            window = await manager.listWindows().first { $0.title.hasPrefix("resize-windows-") }
        }
        let found = try XCTUnwrap(window, "TextEdit's window was not listed")
        XCTAssertTrue(found.isResizable)

        let targets = [
            CGSize(width: 800, height: 600), CGSize(width: 640, height: 480),
            CGSize(width: 777, height: 555),
        ]
        let displays = await Self.displays()
        for target in targets {
            let actual = try await manager.resize(found.id, to: target, centered: true)
            XCTAssertEqual(actual, target)
            let rescanned = await manager.listWindows().first { $0.id == found.id }
            XCTAssertEqual(rescanned?.size, target, "The id should survive a new scan")

            let frame = try XCTUnwrap(
                Self.frame(ofWindowSized: target, processID: textEdit.processIdentifier),
                "TextEdit's window is not on screen at \(target)")
            let display = try XCTUnwrap(
                ScreenGeometry.display(for: frame, in: displays)?.visibleFrame)
            XCTAssertEqual(frame.midX, display.midX, accuracy: 2, "Not centered at \(target)")
            XCTAssertEqual(frame.midY, display.midY, accuracy: 2, "Not centered at \(target)")
        }
    }

    /// Asks the window server instead of the app's own code, so that it checks the real position.
    private static func frame(ofWindowSized size: CGSize, processID: pid_t) -> CGRect? {
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
        let windows = list as? [[String: Any]] ?? []
        return windows.lazy
            .filter { $0[kCGWindowOwnerPID as String] as? pid_t == processID }
            .compactMap { $0[kCGWindowBounds as String] as? NSDictionary }
            .compactMap { CGRect(dictionaryRepresentation: $0) }
            .first { $0.size == size }
    }

    @MainActor
    private static func displays() -> [Display] {
        guard let primary = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map {
            Display(
                frame: ScreenGeometry.flipped($0.frame, primaryDisplayHeight: primary.frame.height),
                visibleFrame: ScreenGeometry.flipped(
                    $0.visibleFrame, primaryDisplayHeight: primary.frame.height))
        }
    }
}
