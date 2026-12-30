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

        for target in [CGSize(width: 800, height: 600), CGSize(width: 640, height: 480)] {
            let actual = try await manager.resize(found.id, to: target, centered: true)
            XCTAssertEqual(actual, target)
            let rescanned = await manager.listWindows().first { $0.id == found.id }
            XCTAssertEqual(rescanned?.size, target, "The id should survive a new scan")
        }
    }
}
