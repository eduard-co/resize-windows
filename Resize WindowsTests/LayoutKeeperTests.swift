// Tests are small programs that check the app for us. The ones in this file check that windows go
// back to the right place when a monitor is connected or disconnected.
//
// Nothing real moves here. The displays are made up, and so is the window manager: it only writes
// down where each window is. The time is made up too, so that the tests don't have to wait.

import XCTest

// Lets the tests see inside the app.
@testable import Resize_Windows

/// Every function in here whose name starts with "test" is run as one test.
@MainActor
final class LayoutKeeperTests: XCTestCase {
    /// The MacBook's own screen, and a bigger monitor to the right of it.
    private let laptop = Display(
        id: "laptop", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 875))
    private let monitor = Display(
        id: "monitor", frame: CGRect(x: 1440, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 1440, y: 25, width: 2560, height: 1415))

    /// The displays that are connected at this point in a test.
    private var displays: [Display] = []

    /// The time in our made-up world, in seconds.
    private var clock = Date(timeIntervalSince1970: 0)

    /// The pretend window manager, and the real LayoutKeeper that we are testing.
    private var manager = PretendWindowManager()
    private lazy var keeper = LayoutKeeper(
        windowManager: manager, displays: { [unowned self] in displays }, canWork: { true })

    // MARK: - The tests

    /// The main story: from the desk to the MacBook alone, and back again.
    func testEachSetOfDisplaysHasItsOwnLayout() async {
        let desk = CGRect(x: 1600, y: 100, width: 2000, height: 1200)
        let mobile = CGRect(x: 50, y: 60, width: 1000, height: 700)

        // At the desk, the window is big and on the monitor.
        displays = [laptop, monitor]
        let window = await manager.add(desk)
        await wait(rounds: 3)

        // The monitor is unplugged, and macOS throws the window somewhere on the laptop. The person
        // then puts it where they like it.
        await change(to: [laptop], macOSMoves: [window: CGRect(x: 0, y: 25, width: 900, height: 600)])
        await manager.put(window, at: mobile)
        await wait(rounds: 3)

        // Back at the desk, it goes back to its place on the monitor.
        await change(to: [laptop, monitor], macOSMoves: [:])
        await assertFrame(of: window, is: desk)
        await wait(rounds: 3)

        // And without the monitor, to its place on the laptop.
        await change(
            to: [laptop], macOSMoves: [window: CGRect(x: 0, y: 25, width: 1440, height: 875)])
        await assertFrame(of: window, is: mobile)
    }

    /// The settings list every set of displays we know, and can forget the ones not in use.
    func testListsAndForgetsSets() async throws {
        displays = [laptop, monitor]
        let window = await manager.add(CGRect(x: 1600, y: 100, width: 800, height: 600))
        await wait(rounds: 3)
        XCTAssertEqual(keeper.remembered.map(\.isConnected), [true])
        XCTAssertEqual(keeper.remembered.map(\.windowCount), [1])

        let thrown = CGRect(x: 0, y: 25, width: 800, height: 600)
        await change(to: [laptop], macOSMoves: [window: thrown])
        await wait(rounds: 3)

        // The connected one is first.
        XCTAssertEqual(keeper.remembered.map(\.isConnected), [true, false])
        XCTAssertEqual(keeper.remembered.first?.id, DisplaySetup([laptop]))

        // After forgetting the desk, the window stays where macOS puts it.
        keeper.forget(try XCTUnwrap(DisplaySetup([laptop, monitor])))
        XCTAssertEqual(keeper.remembered.count, 1)
        await change(to: [laptop, monitor], macOSMoves: [:])
        await assertFrame(of: window, is: thrown)
    }

    /// The MacBook's own screen comes first in the name, whatever the order.
    func testNamesOfSets() {
        let builtIn = Display(
            id: "a", name: "Built-in", isBuiltIn: true, frame: laptop.frame,
            visibleFrame: laptop.visibleFrame)
        let other = Display(
            id: "b", name: "A monitor", frame: monitor.frame, visibleFrame: monitor.visibleFrame)

        XCTAssertEqual(RememberedDisplays.Names([other, builtIn]).text, "Built-in + A monitor")
        XCTAssertTrue(RememberedDisplays.Names([builtIn]).isOnlyBuiltIn)
        XCTAssertFalse(RememberedDisplays.Names([other, builtIn]).isOnlyBuiltIn)
    }

    /// The monitor alone, with the MacBook closed, is a set of its own too.
    func testTheMonitorAloneIsAnotherSet() async {
        // Alone, the monitor is the main display, so it starts at 0.
        let alone = Display(
            id: "monitor", frame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 0, y: 25, width: 2560, height: 1415))
        let both = CGRect(x: 1600, y: 100, width: 800, height: 600)
        let closed = CGRect(x: 900, y: 300, width: 1200, height: 900)

        displays = [laptop, monitor]
        let window = await manager.add(both)
        await wait(rounds: 3)

        await change(to: [alone], macOSMoves: [window: CGRect(x: 0, y: 25, width: 800, height: 600)])
        await manager.put(window, at: closed)
        await wait(rounds: 3)

        await change(to: [laptop, monitor], macOSMoves: [:])
        await assertFrame(of: window, is: both)
        await wait(rounds: 3)

        await change(to: [alone], macOSMoves: [:])
        await assertFrame(of: window, is: closed)
    }

    /// If the monitor is now on the other side, the window keeps its place on the monitor.
    func testPlacesMoveAlongWithTheDisplay() async {
        displays = [laptop, monitor]
        let window = await manager.add(CGRect(x: 1540, y: 100, width: 800, height: 600))
        await wait(rounds: 3)

        // Now the monitor is on the left. Places to the left of the main display are below 0.
        let left = Display(
            id: "monitor", frame: CGRect(x: -2560, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: -2560, y: 25, width: 2560, height: 1415))
        await change(to: [laptop, left], macOSMoves: [:])

        // It was 100 points from the monitor's left edge, and it still is.
        await assertFrame(of: window, is: CGRect(x: -2460, y: 100, width: 800, height: 600))
    }

    /// With displays we don't know yet, windows stay put, except for one that is too big.
    func testNewDisplaysOnlyShrinkWhatDoesNotFit() async {
        displays = [laptop, monitor]
        let small = await manager.add(CGRect(x: 1600, y: 100, width: 800, height: 600))
        let big = await manager.add(CGRect(x: 1600, y: 100, width: 2000, height: 1200))
        await wait(rounds: 3)

        let thrown = CGRect(x: 30, y: 40, width: 800, height: 600)
        await change(
            to: [laptop],
            macOSMoves: [small: thrown, big: CGRect(x: 30, y: 40, width: 2000, height: 1200)])

        await assertFrame(of: small, is: thrown)
        await assertFrame(of: big, is: laptop.visibleFrame)
    }

    /// macOS can move windows just before it tells us about the change. That must not count.
    func testIgnoresMovesRightBeforeAChange() async {
        let desk = CGRect(x: 1600, y: 100, width: 800, height: 600)
        displays = [laptop, monitor]
        let window = await manager.add(desk)
        await wait(rounds: 3)

        // The window has moved already, and we take one more photo before we hear about it.
        await manager.put(window, at: CGRect(x: 0, y: 25, width: 800, height: 600))
        await wait(rounds: 1)
        await change(to: [laptop], macOSMoves: [:])
        await change(to: [laptop, monitor], macOSMoves: [:])

        await assertFrame(of: window, is: desk)
    }

    /// While the displays keep changing, nothing may move.
    func testWaitsUntilTheDisplaysAreCalm() async {
        let desk = CGRect(x: 1600, y: 100, width: 800, height: 600)
        let thrown = CGRect(x: 0, y: 25, width: 800, height: 600)
        displays = [laptop, monitor]
        let window = await manager.add(desk)
        await wait(rounds: 3)
        await manager.put(window, at: thrown)

        // Something changes every second, five times in a row.
        for _ in 0..<5 {
            keeper.displaysChanged(at: clock)
            clock += 1
            await keeper.step(at: clock)
            await assertFrame(of: window, is: thrown)
        }

        // Then it is quiet, and the window goes back.
        await wait(rounds: 1)
        await assertFrame(of: window, is: desk)
    }

    /// A window on another desktop gets its place once it shows up.
    func testWaitsForWindowsOnAnotherDesktop() async {
        let desk = CGRect(x: 1600, y: 100, width: 800, height: 600)
        displays = [laptop, monitor]
        let window = await manager.add(desk)
        await wait(rounds: 3)

        await change(to: [laptop], macOSMoves: [window: CGRect(x: 0, y: 25, width: 800, height: 600)])
        await wait(rounds: 3)

        // The window is on another desktop now, where we can't move it.
        await manager.setReachable(window, false)
        await change(to: [laptop, monitor], macOSMoves: [:])
        await wait(rounds: 3)

        await manager.setReachable(window, true)
        await wait(rounds: 1)
        await assertFrame(of: window, is: desk)
    }

    /// If macOS reports no display, or one without an id, there is nothing to go by.
    func testUnknownDisplaysAreNoSetup() {
        XCTAssertNil(DisplaySetup([]))
        XCTAssertNil(DisplaySetup([Display(frame: laptop.frame, visibleFrame: laptop.frame)]))
    }

    // MARK: - Helpers

    /// Lets some rounds of two seconds go by.
    private func wait(rounds: Int) async {
        for _ in 0..<rounds {
            clock += 2
            await keeper.step(at: clock)
        }
    }

    /// Connects or disconnects a display, does what macOS does to the windows, and waits until our
    /// app has reacted.
    private func change(to new: [Display], macOSMoves moves: [WindowInfo.ID: CGRect]) async {
        keeper.displaysChanged(at: clock)
        displays = new
        for (window, frame) in moves { await manager.put(window, at: frame) }
        await wait(rounds: 1)
    }

    /// Checks where a window is. "file" and "line" make a failure point at the test that asked.
    private func assertFrame(
        of window: WindowInfo.ID, is frame: CGRect, file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let actual = await manager.frames[window]
        XCTAssertEqual(actual, frame, file: file, line: line)
    }

    /// Hands the pretend window manager the displays, because it has to say which one a window is on.
    override func setUp() async throws {
        await manager.use { [unowned self] in await self.displays }
    }
}

/// A window manager for the tests. Its windows are only numbers in a list.
private actor PretendWindowManager {
    /// Where each window is.
    var frames: [WindowInfo.ID: CGRect] = [:]

    /// The windows on another desktop.
    private var unreachable: Set<WindowInfo.ID> = []

    /// A way to ask the test which displays there are.
    private var displays: @Sendable () async -> [Display] = { [] }

    func use(displays: @escaping @Sendable () async -> [Display]) { self.displays = displays }

    /// Opens a new window and answers with its id.
    func add(_ frame: CGRect) -> WindowInfo.ID {
        let id = UUID()
        frames[id] = frame
        return id
    }

    func put(_ id: WindowInfo.ID, at frame: CGRect) { frames[id] = frame }

    func setReachable(_ id: WindowInfo.ID, _ isReachable: Bool) {
        if isReachable { unreachable.remove(id) } else { unreachable.insert(id) }
    }

    func listWindows() async -> [WindowInfo] {
        let displays = await displays()

        return frames.filter { !unreachable.contains($0.key) }.map { id, frame in
            WindowInfo(
                id: id, processID: 1, appName: "App", title: "Window", frame: frame,
                display: ScreenGeometry.display(for: frame, in: displays), isMinimized: false,
                isFullScreen: false, isResizable: true)
        }
    }

    func openWindows() async -> Set<WindowInfo.ID> { Set(frames.keys) }

    func move(_ id: WindowInfo.ID, to frame: CGRect) async throws -> CGRect {
        guard !unreachable.contains(id) else { throw WindowError.windowClosed }
        frames[id] = frame
        return frame
    }

    /// The tests here never use this one, but every window manager must have it.
    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize { size }
}

/// Says that the pretend window manager can do everything a real one must. An "extension" adds
/// something to code that already exists. If this were said at the top, the code wouldn't compile.
extension PretendWindowManager: WindowManaging {}
