import XCTest

@testable import Resize_Windows

final class ScreenGeometryTests: XCTestCase {
    private let main = CGRect(x: 0, y: 25, width: 1440, height: 875)
    private let right = CGRect(x: 1440, y: 0, width: 1920, height: 1080)

    func testFlippedMovesTheOriginToTheTopLeft() {
        // A 900-point-high display with a 25-point menu bar and a 70-point Dock.
        let visible = CGRect(x: 0, y: 70, width: 1440, height: 805)
        XCTAssertEqual(
            ScreenGeometry.flipped(visible, primaryDisplayHeight: 900),
            CGRect(x: 0, y: 25, width: 1440, height: 805))
    }

    func testDisplayIsTheOneShowingMostOfTheWindow() {
        let window = CGRect(x: 1300, y: 100, width: 800, height: 600)
        XCTAssertEqual(ScreenGeometry.display(for: window, in: [main, right]), right)
    }

    func testDisplayFallsBackToTheFirst() {
        let window = CGRect(x: -5000, y: 0, width: 100, height: 100)
        XCTAssertEqual(ScreenGeometry.display(for: window, in: [main, right]), main)
        XCTAssertNil(ScreenGeometry.display(for: window, in: []))
    }

    func testOriginIsKeptWhenTheWindowFits() {
        let origin = CGPoint(x: 100, y: 100)
        XCTAssertEqual(
            ScreenGeometry.origin(
                for: CGSize(width: 800, height: 600), near: origin, in: main), origin)
    }

    func testOriginMovesJustEnoughToStayVisible() {
        XCTAssertEqual(
            ScreenGeometry.origin(
                for: CGSize(width: 1280, height: 720), near: CGPoint(x: 600, y: 500), in: main),
            CGPoint(x: 160, y: 180))
    }

    func testCenteredOriginUsesTheMiddleOfTheDisplay() {
        XCTAssertEqual(
            ScreenGeometry.centeredOrigin(for: CGSize(width: 1280, height: 720), in: right),
            CGPoint(x: 1760, y: 180))
    }

    func testCenteredOriginKeepsAnOversizedWindowReachable() {
        XCTAssertEqual(
            ScreenGeometry.centeredOrigin(for: CGSize(width: 2560, height: 1440), in: main),
            CGPoint(x: 0, y: 25))
    }

    func testOversizedWindowIsPinnedToTheTopLeft() {
        XCTAssertEqual(
            ScreenGeometry.origin(
                for: CGSize(width: 2560, height: 1440), near: CGPoint(x: 600, y: 500), in: main),
            CGPoint(x: 0, y: 25))
    }
}
