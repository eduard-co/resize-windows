import XCTest

@testable import Resize_Windows

final class ResolutionTests: XCTestCase {
    func testEveryPresetMatchesItsAspectRatio() {
        for ratio in AspectRatio.allCases {
            for resolution in ratio.resolutions {
                let actual = Double(resolution.width) / Double(resolution.height)
                XCTAssertEqual(actual, ratio.value, accuracy: 0.001, resolution.label)
            }
        }
    }

    func testPresetsAreUniqueAndSortedBySize() {
        for ratio in AspectRatio.allCases {
            let widths = ratio.resolutions.map(\.width)
            XCTAssertEqual(widths, Set(widths).sorted(), ratio.rawValue)
        }
    }

    func testTypedSizesAreRead() {
        XCTAssertEqual(Resolution(width: "1234", height: " 567 "), Resolution(1234, 567))
        XCTAssertEqual(Resolution(width: "50", height: "16384"), Resolution(50, 16384))
    }

    func testInvalidTypedSizesAreRejected() {
        for (width, height) in [
            ("", "600"), ("800", ""), ("abc", "600"), ("800.5", "600"), ("-800", "600"),
            ("0", "600"), ("49", "600"), ("800", "16385"), ("99999999999999999999", "600"),
        ] {
            XCTAssertNil(Resolution(width: width, height: height), "\(width) x \(height)")
        }
    }

    func testFitsNeedsBothDimensions() {
        let available = CGSize(width: 1440, height: 800)
        XCTAssertTrue(Resolution(1440, 800).fits(in: available))
        XCTAssertFalse(Resolution(1440, 900).fits(in: available))
        XCTAssertFalse(Resolution(1600, 800).fits(in: available))
    }
}
