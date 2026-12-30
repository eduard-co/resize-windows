// Tests are small programs that check the app for us. Each one tries something and compares what
// happened with what should have happened. If someone breaks the app by accident, a test fails and
// says so. They aren't part of the app that people use.
//
// The tests in this file check the sizes in Resolution.swift.
//
// Two words used in every test:
//   XCTAssertEqual   "These two must be the same, otherwise the test fails."
//   XCTAssertTrue    "This must be true, otherwise the test fails."

// XCTest is Apple's toolbox for writing tests.
import XCTest

// Lets the tests see inside the app. "@testable" opens up parts that are normally closed to
// outsiders.
@testable import Resize_Windows

/// Every function in here whose name starts with "test" is run as one test.
final class ResolutionTests: XCTestCase {
    /// Is every size really the shape it is listed under? A typing mistake in one of the lists
    /// would show up here.
    func testEveryPresetMatchesItsAspectRatio() {
        // Go through every shape, and through every size in it.
        for ratio in AspectRatio.allCases {
            for resolution in ratio.resolutions {
                let actual = Double(resolution.width) / Double(resolution.height)

                // "accuracy" allows a tiny difference, because 1366 × 768 isn't exactly 16:9.
                // The label at the end is shown if the test fails, to say which size was wrong.
                XCTAssertEqual(actual, ratio.value, accuracy: 0.001, resolution.label)
            }
        }
    }

    /// Is each list in order, smallest first, with no size in it twice?
    func testPresetsAreUniqueAndSortedBySize() {
        for ratio in AspectRatio.allCases {
            // Take just the widths from the list.
            let widths = ratio.resolutions.map(\.width)

            // A "Set" throws away anything that is there twice. If the widths are still the same
            // after doing that and putting them in order, the list was already correct.
            XCTAssertEqual(widths, Set(widths).sorted(), ratio.rawValue)
        }
    }

    /// Does the app understand good sizes that someone types?
    func testTypedSizesAreRead() {
        // Extra spaces around a number shouldn't matter.
        XCTAssertEqual(Resolution(width: "1234", height: " 567 "), Resolution(1234, 567))

        // The smallest and the biggest number that are allowed.
        XCTAssertEqual(Resolution(width: "50", height: "16384"), Resolution(50, 16384))
    }

    /// Does the app turn down bad sizes that someone types?
    func testInvalidTypedSizesAreRejected() {
        // Each pair has something wrong with it: a number is missing, isn't a number, isn't
        // whole, is below zero, is too small or is too big.
        for (width, height) in [
            ("", "600"), ("800", ""), ("abc", "600"), ("800.5", "600"), ("-800", "600"),
            ("0", "600"), ("49", "600"), ("800", "16385"), ("99999999999999999999", "600"),
        ] {
            // "Nil" means "nothing": the app must not make a size out of this.
            XCTAssertNil(Resolution(width: width, height: height), "\(width) x \(height)")
        }
    }

    /// A size only fits on the screen if it is narrow enough AND short enough.
    func testFitsNeedsBothDimensions() {
        let available = CGSize(width: 1440, height: 800)

        // Exactly as big as the space: that still fits.
        XCTAssertTrue(Resolution(1440, 800).fits(in: available))

        // Too tall.
        XCTAssertFalse(Resolution(1440, 900).fits(in: available))

        // Too wide.
        XCTAssertFalse(Resolution(1600, 800).fits(in: available))
    }

    /// The pop-up starts on the shape that the window already has.
    func testClosestRatio() {
        // Sizes from the lists belong to their own list, even if the shape isn't exact.
        for ratio in AspectRatio.allCases {
            for size in ratio.resolutions { XCTAssertEqual(AspectRatio.closest(to: size), ratio) }
        }
        XCTAssertEqual(AspectRatio.closest(to: Resolution(1000, 751)), .fourThree)
        XCTAssertEqual(AspectRatio.closest(to: Resolution(1000, 624)), .sixteenTen)
        XCTAssertEqual(AspectRatio.closest(to: Resolution(3000, 500)), .sixteenNine)
        XCTAssertEqual(AspectRatio.closest(to: Resolution(500, 2000)), .fourThree)
    }
}
