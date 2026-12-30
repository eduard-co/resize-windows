// Tests are small programs that check the app for us: each one tries something and compares the
// result with the right answer. The tests in this file check the sums in ScreenGeometry.swift,
// which work out where a window goes on the screen.
//
// Reading the numbers: x is the distance from the left and y the distance from the top. The first
// number we give XCTAssertEqual is what the app worked out, and the second is the right answer.

import XCTest

// Lets the tests see inside the app.
@testable import Resize_Windows

/// Every function in here whose name starts with "test" is run as one test.
final class ScreenGeometryTests: XCTestCase {
    // Two pretend displays, side by side. No real ones are needed, because these are only sums.

    /// The free space on the main display. It starts at y 25, because the menu bar takes up the
    /// top 25 points.
    private let main = CGRect(x: 0, y: 25, width: 1440, height: 875)

    /// A second, bigger display. It starts at x 1440, exactly where the main one ends.
    private let right = CGRect(x: 1440, y: 0, width: 1920, height: 1080)

    /// Both of them together, the way the app describes displays: the whole display first, then
    /// the free space on it. The second one has no menu bar, so there both are the same.
    private var displays: [Display] {
        [
            Display(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: main),
            Display(frame: right, visibleFrame: right),
        ]
    }

    /// Is a rectangle that is measured from the bottom turned the right way up?
    func testFlippedMovesTheOriginToTheTopLeft() {
        // A 900-point-high display with a 25-point menu bar and a 70-point Dock.
        let visible = CGRect(x: 0, y: 70, width: 1440, height: 805)

        // Measured from the top, the free space starts right below the menu bar, at 25.
        XCTAssertEqual(
            ScreenGeometry.flipped(visible, primaryDisplayHeight: 900),
            CGRect(x: 0, y: 25, width: 1440, height: 805))
    }

    /// If a window sits across two displays, do we pick the one that shows more of it?
    func testDisplayIsTheOneShowingMostOfTheWindow() {
        // 140 points of this window's width are on the main display, and 660 on the right one.
        let window = CGRect(x: 1300, y: 100, width: 800, height: 600)

        // Counting starts at 0, so displays[1] is the second display.
        XCTAssertEqual(ScreenGeometry.display(for: window, in: displays), displays[1])
    }

    /// What if the window isn't on any display? Then we use the first one.
    func testDisplayFallsBackToTheFirst() {
        // This window is far away to the left, where nobody can see it.
        let window = CGRect(x: -5000, y: 0, width: 100, height: 100)
        XCTAssertEqual(ScreenGeometry.display(for: window, in: displays), displays[0])

        // And with no displays at all, the answer is nil, which means "nothing".
        XCTAssertNil(ScreenGeometry.display(for: window, in: []))
    }

    /// A window that already fits should stay exactly where it is.
    func testOriginIsKeptWhenTheWindowFits() {
        let origin = CGPoint(x: 100, y: 100)
        XCTAssertEqual(
            ScreenGeometry.origin(
                for: CGSize(width: 800, height: 600), near: origin, in: main), origin)
    }

    /// A window that would stick out should move, but no further than it has to.
    func testOriginMovesJustEnoughToStayVisible() {
        // The display is 1440 wide and the window 1280, so it can start at 160 at most.
        // The display's bottom edge is at 900 and the window is 720 tall, so 180 at most.
        XCTAssertEqual(
            ScreenGeometry.origin(
                for: CGSize(width: 1280, height: 720), near: CGPoint(x: 600, y: 500), in: main),
            CGPoint(x: 160, y: 180))
    }

    /// Is a centered window really in the middle, also on the second display?
    func testCenteredOriginUsesTheMiddleOfTheDisplay() {
        // There are 1920 - 1280 = 640 points to spare, so 320 on each side: 1440 + 320 = 1760.
        // From top to bottom, 1080 - 720 = 360 points are left, so 180 above and 180 below.
        XCTAssertEqual(
            ScreenGeometry.centeredOrigin(for: CGSize(width: 1280, height: 720), in: right),
            CGPoint(x: 1760, y: 180))
    }

    /// Does the window stay where it is with centering off, and go to the middle with it on?
    func testFrameFollowsTheCenteringChoice() {
        let size = CGSize(width: 800, height: 600)
        let origin = CGPoint(x: 100, y: 100)
        XCTAssertEqual(
            ScreenGeometry.frame(for: size, near: origin, in: main, centered: false),
            CGRect(origin: origin, size: size))
        XCTAssertEqual(
            ScreenGeometry.frame(for: size, near: origin, in: main, centered: true).midX, main.midX)
    }

    /// If we center a window that is bigger than the display, its top-left corner must still be
    /// on the screen. Otherwise nobody could reach the title bar to drag the window.
    func testCenteredOriginKeepsAnOversizedWindowReachable() {
        XCTAssertEqual(
            ScreenGeometry.centeredOrigin(for: CGSize(width: 2560, height: 1440), in: main),
            CGPoint(x: 0, y: 25))
    }

    /// The same, for when centering is switched off.
    func testOversizedWindowIsPinnedToTheTopLeft() {
        XCTAssertEqual(
            ScreenGeometry.origin(
                for: CGSize(width: 2560, height: 1440), near: CGPoint(x: 600, y: 500), in: main),
            CGPoint(x: 0, y: 25))
    }
}
