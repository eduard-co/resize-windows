// Tests are small programs that check the app for us. The ones in this file check the extras of the
// Debug build, the version for developers: the pretend displays and the lines in the live log.

import XCTest

// Lets the tests see inside the app.
@testable import Resize_Windows

/// Every function in here whose name starts with "test" is run as one test.
@MainActor
final class DebugOptionsTests: XCTestCase {
    /// Two made-up displays, next to each other.
    private let laptop = Display(
        id: "laptop", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 875))
    private let monitor = Display(
        id: "monitor", frame: CGRect(x: 1440, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 1440, y: 25, width: 2560, height: 1415))

    /// An unplugged display is gone, but the last one always stays.
    func testUnplugging() {
        let both = [laptop, monitor]
        XCTAssertEqual(DebugOptions.apply(.nothing, to: both), both)
        XCTAssertEqual(DebugOptions.apply(.unplugged("monitor"), to: both), [laptop])
        XCTAssertEqual(DebugOptions.apply(.unplugged("laptop"), to: [laptop]), [laptop])
    }

    /// The extra monitor comes last and doesn't cover a real display.
    func testExtraMonitor() throws {
        let displays = DebugOptions.apply(.extraMonitor, to: [laptop, monitor])
        XCTAssertEqual(displays.count, 3)

        let extra = try XCTUnwrap(displays.last)
        XCTAssertFalse(extra.frame.intersects(laptop.frame))
        XCTAssertFalse(extra.frame.intersects(monitor.frame))
    }

    /// The log says what was asked for and what came out of it.
    func testTheLogShowsAResize() {
        let log = DebugLog()
        let window = window(CGRect(x: 0, y: 25, width: 500, height: 400))
        log.scanned([window], took: .milliseconds(12))
        log.resized(
            window.id, asked: CGSize(width: 800, height: 600), got: CGSize(width: 800, height: 612),
            took: .milliseconds(90))

        XCTAssertEqual(
            log.lines.map(\.text),
            ["Scan: 1 windows in 12 ms", "TextEdit: asked for 800 × 600, got 800 × 612 (90 ms)"])
    }

    /// A scan that finds nothing new adds no line, and a closed window adds one.
    func testTheLogShowsOnlyChanges() {
        let log = DebugLog()
        let window = window(CGRect(x: 0, y: 25, width: 500, height: 400))
        log.scanned([window], took: .milliseconds(10))
        log.scanned([window], took: .milliseconds(20))
        XCTAssertEqual(log.lines.count, 1)
        XCTAssertEqual(log.slowestScan, .milliseconds(20))

        log.scanned([], took: .milliseconds(10))
        XCTAssertEqual(log.lines.last?.text, "TextEdit: a window is no longer listed")
    }

    /// Makes a made-up TextEdit window.
    private func window(_ frame: CGRect) -> WindowInfo {
        WindowInfo(
            id: UUID(), processID: 1, appName: "TextEdit", title: "Private title", frame: frame,
            display: laptop, isMinimized: false, isFullScreen: false, isResizable: true)
    }
}
