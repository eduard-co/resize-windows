// Checks where the menu bar pop-up goes, using made-up screens and icons.

import XCTest

@testable import Resize_Windows

final class PopupPlacementTests: XCTestCase {
    /// A screen 1440 wide and 900 high. The menu bar takes the top 30, so 870 are left.
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 870)

    private func icon(at x: CGFloat) -> CGRect { CGRect(x: x, y: 870, width: 30, height: 30) }

    func testIsCenteredUnderTheIcon() {
        let placement = PopupPlacement(iconFrame: icon(at: 700), screen: screen)
        XCTAssertEqual(placement.windowFrame.midX, 715)
        XCTAssertEqual(placement.windowFrame.maxY, 870)
        XCTAssertEqual(placement.iconPosition, 0.5)
    }

    func testStaysOnTheScreenNearItsSides() {
        let right = PopupPlacement(iconFrame: icon(at: 1400), screen: screen)
        XCTAssertEqual(right.windowFrame.maxX - PopupStyle.margin, 1428)

        // It still grows out of the icon, which is now closer to the pop-up's right edge.
        XCTAssertEqual(right.iconPosition, (1415 - 1092) / 336, accuracy: 0.001)

        let left = PopupPlacement(iconFrame: icon(at: 0), screen: screen)
        XCTAssertEqual(left.windowFrame.minX + PopupStyle.margin, 12)
    }

    func testIsShorterOnASmallScreen() {
        let small = CGRect(x: 0, y: 70, width: 1024, height: 530)
        let icon = CGRect(x: 500, y: 600, width: 30, height: 30)
        let placement = PopupPlacement(iconFrame: icon, screen: small)
        XCTAssertEqual(placement.windowFrame.minY, 70)
        XCTAssertEqual(placement.windowFrame.height, 530)
    }
}
