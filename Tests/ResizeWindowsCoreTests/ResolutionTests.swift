import XCTest

@testable import ResizeWindowsCore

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

    func testFitsNeedsBothDimensions() {
        let available = CGSize(width: 1440, height: 800)
        XCTAssertTrue(Resolution(1440, 800).fits(in: available))
        XCTAssertFalse(Resolution(1440, 900).fits(in: available))
        XCTAssertFalse(Resolution(1600, 800).fits(in: available))
    }
}
