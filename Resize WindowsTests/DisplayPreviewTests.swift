// Tests are small programs that check the app for us. The one in this file checks the shape of the
// small picture of the display. If the shape is wrong, part of the display is cut off, and a window
// near the bottom seems to run off the screen.

import SwiftUI
import XCTest

// Lets the test see inside the app.
@testable import Resize_Windows

/// Checks the small picture of the display.
@MainActor
final class DisplayPreviewTests: XCTestCase {
    /// Without its dark frame, does the picture have the same shape as the real display?
    func testTheScreenKeepsItsShape() {
        // The sizes of a big monitor and of a MacBook.
        for size in [CGSize(width: 2560, height: 1440), CGSize(width: 1512, height: 982)] {
            let frame = CGRect(origin: .zero, size: size)
            let preview = DisplayPreview(display: Display(frame: frame, visibleFrame: frame))

            // Ask the picture how big it wants to be if it can be 300 wide and as tall as it likes.
            let picture = NSHostingController(rootView: preview)
                .sizeThatFits(in: CGSize(width: 300, height: 1000))

            // Take away the dark frame, which is on both sides.
            let width = picture.width - 2 * DisplayPreview.border
            let height = picture.height - 2 * DisplayPreview.border

            // The width divided by the height must be the same, give or take a little rounding.
            XCTAssertEqual(width / height, size.width / size.height, accuracy: 0.02)
        }
    }
}
