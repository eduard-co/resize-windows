// Tests are small programs that check the app for us. The ones in this file check the list of sizes
// that people can change in the settings, and whether it is saved correctly.

import XCTest

// Lets the tests see inside the app.
@testable import Resize_Windows

/// Every function in here whose name starts with "test" is run as one test.
@MainActor
final class SizeListTests: XCTestCase {
    /// Without any changes, the list is the ready-made one, and there is no column for own sizes.
    func testStartsWithEveryReadyMadeSize() {
        let sizes = SizeList()
        XCTAssertEqual(sizes.groups, AspectRatio.allCases.map(SizeGroup.ratio))
        XCTAssertEqual(sizes.groups.flatMap(sizes.sizes(in:)), SizeList.builtIn)
    }

    /// Own sizes get a column, in order of size, and never twice.
    func testOwnSizesAreSortedAndUnique() {
        var sizes = SizeList()
        for size in [Resolution(1200, 750), Resolution(1000, 1000), Resolution(1200, 750)] {
            sizes.add(size)
        }

        XCTAssertEqual(sizes.groups.last, .own)
        XCTAssertEqual(sizes.sizes(in: .own), [Resolution(1000, 1000), Resolution(1200, 750)])

        sizes.remove(Resolution(1000, 1000))
        XCTAssertEqual(sizes.own, [Resolution(1200, 750)])
    }

    /// There is a limit, because the main window has no room for more.
    func testThereIsRoomForEightOwnSizes() {
        var sizes = SizeList()
        for number in 1...10 { sizes.add(Resolution(1000 + number, 500)) }

        XCTAssertEqual(sizes.own.count, 8)
        XCTAssertTrue(sizes.isFull)

        // No ready-made column may be longer, or the window would be too small for it.
        for ratio in AspectRatio.allCases {
            XCTAssertLessThanOrEqual(ratio.resolutions.count, SizeList.mostOwn)
        }
    }

    /// Adding a ready-made size that was turned off just turns it on again.
    func testAddingAHiddenSizeShowsIt() {
        var sizes = SizeList()
        let size = Resolution(800, 600)
        sizes.show(size, false)
        XCTAssertFalse(sizes.contains(size))
        XCTAssertFalse(sizes.sizes(in: .ratio(.fourThree)).contains(size))

        sizes.add(size)
        XCTAssertTrue(sizes.contains(size))
        XCTAssertTrue(sizes.own.isEmpty)
    }

    /// A column without sizes disappears, but the very last size can't be turned off.
    func testOneSizeAlwaysStays() {
        var sizes = SizeList()
        for size in AspectRatio.fourThree.resolutions { sizes.show(size, false) }
        XCTAssertEqual(sizes.groups, [.ratio(.sixteenNine), .ratio(.sixteenTen)])

        for size in SizeList.builtIn { sizes.show(size, false) }
        XCTAssertEqual(sizes.groups.flatMap(sizes.sizes(in:)).count, 1)

        sizes.showAll()
        XCTAssertEqual(sizes, SizeList())
    }

    /// What we save must come back the same, also when a part of it is damaged.
    func testSavingAndReading() throws {
        // A place of its own for the settings, so that the real ones stay as they are.
        let name = "SizeListTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("sizes.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

        let storage = SizeStorage(defaults: defaults, sharedFile: file)
        XCTAssertEqual(storage.load(), SizeList())

        var sizes = SizeList()
        sizes.add(Resolution(1000, 1000))
        sizes.show(Resolution(800, 600), false)
        storage.save(sizes)
        XCTAssertEqual(storage.load(), sizes)

        // The Safari button reads this file. It expects pairs of numbers.
        let shared = try JSONDecoder().decode([String: [[Int]]].self, from: Data(contentsOf: file))
        XCTAssertEqual(shared, ["own": [[1000, 1000]], "hidden": [[800, 600]]])

        let damaged = SizeList(own: ["hello", "1 × 2 × 3", "1200 × 750"], hidden: ["1 × 1"])
        XCTAssertEqual(damaged.own, [Resolution(1200, 750)])
        XCTAssertTrue(damaged.hidden.isEmpty)
    }

    /// The pop-up only starts on a shape that still has sizes.
    func testClosestShapeSkipsHiddenOnes() {
        let size = Resolution(800, 600)
        XCTAssertEqual(AspectRatio.closest(to: size, in: [.sixteenNine, .sixteenTen]), .sixteenTen)
        XCTAssertNil(AspectRatio.closest(to: size, in: []))
    }
}
