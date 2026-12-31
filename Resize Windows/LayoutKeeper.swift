// Puts windows back where they were when a monitor is connected or disconnected.
//
// macOS moves the windows as soon as a monitor is gone, so by then it is too late to ask where they
// were. That is why this file works like someone who takes a photo every two seconds. When the
// displays change, it stops taking photos, waits until things are calm, and then uses the last good
// photo it has for the displays that are connected now.
//
// Nothing is saved on the Mac: when the app quits, the photos are gone.

import AppKit
import Combine

/// Remembers where the windows are for each combination of displays, and puts them back.
///
/// A "class" is something that everyone who uses it shares. "ObservableObject" and "@Published" let
/// the settings redraw by themselves when the list below changes.
final class LayoutKeeper: ObservableObject {
    /// How long the displays have to stay the same before we move anything, in seconds. Connecting
    /// a monitor makes them change several times in a row, and macOS moves windows itself first.
    static let calmTime: TimeInterval = 2

    /// The helper that finds and moves the real windows.
    private let windowManager: any WindowManaging

    /// Two questions we ask again and again: which displays are there, and can we work right now?
    /// They are handed in from outside, so that the tests can give pretend answers. "@MainActor"
    /// means that they are asked in the part of the app that draws the screen.
    private let displays: @MainActor () -> [Display]
    private let canWork: @MainActor () -> Bool

    /// The places we remember. First look up the displays, then the window.
    private var layouts: [DisplaySetup: [WindowInfo.ID: WindowPlace]] = [:]

    /// The sets of displays we remember, for the settings to show. The connected one comes first.
    @Published private(set) var remembered: [RememberedDisplays] = []

    /// What the displays in each set are called. macOS only tells us while they are connected, so we
    /// have to write it down.
    private var names: [DisplaySetup: RememberedDisplays.Names] = [:]

    /// The newest photo. It only counts once the next one is taken. If the displays change before
    /// that, it may show windows that macOS was already moving, so then we throw it away.
    private var newest: [WindowInfo.ID: WindowPlace]?

    /// The displays that were connected the last time we looked.
    private var lastSetup: DisplaySetup?

    /// When the displays last changed, or nil ("nothing") if we have already dealt with that.
    private var changedAt: Date?

    /// Counts the changes. Moving windows takes a while, and this tells us if the displays changed
    /// again in the meantime.
    private var changeCount = 0

    /// Windows that we couldn't reach, for example because they are on another desktop. They get
    /// their place as soon as they show up.
    private var waiting: [WindowInfo.ID: WindowPlace] = [:]

    /// The work that repeats every two seconds, or nil while this is switched off.
    private var loop: Task<Void, Never>?

    /// Sets everything up, but doesn't start yet.
    init(
        windowManager: any WindowManaging,
        displays: @escaping @MainActor () -> [Display] = AccessibilityWindowManager.displays,
        canWork: @escaping @MainActor () -> Bool = { LayoutKeeper.macIsInUse() }
    ) {
        self.windowManager = windowManager
        self.displays = displays
        self.canWork = canWork
    }

    // MARK: - On and off

    /// Starts remembering.
    func start() {
        guard loop == nil else { return }

        // Ask macOS to run `displaysWillOrDidChange`, at the end of this file, when the displays
        // change. The last part tells that function which LayoutKeeper it is for.
        CGDisplayRegisterReconfigurationCallback(
            displaysWillOrDidChange, Unmanaged.passUnretained(self).toOpaque())

        // "[weak self]" means: use this LayoutKeeper if it still exists, but don't keep it alive.
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.step()

                // "tolerance" lets the Mac do this a little later, together with other work. That
                // saves energy.
                try? await Task.sleep(for: .seconds(2), tolerance: .seconds(1))
            }
        }
    }

    /// Stops, and forgets everything.
    func stop() {
        guard let loop else { return }
        loop.cancel()
        self.loop = nil

        CGDisplayRemoveReconfigurationCallback(
            displaysWillOrDidChange, Unmanaged.passUnretained(self).toOpaque())

        layouts = [:]
        newest = nil
        lastSetup = nil
        changedAt = nil
        waiting = [:]

        names = [:]
        updateRemembered()

        // If we are in the middle of moving windows, this makes that stop too.
        changeCount += 1
    }

    /// Forgets the places for one set of displays. The settings have a button for it.
    func forget(_ setup: DisplaySetup) {
        layouts[setup] = nil
        updateRemembered()
    }

    /// Makes the list for the settings again.
    private func updateRemembered() {
        // The newest photo doesn't count yet, but its windows would be missing from the list.
        var counts = layouts.mapValues(\.count)
        if let lastSetup, let newest {
            counts[lastSetup] = Set(newest.keys).union((layouts[lastSetup] ?? [:]).keys).count
        }

        // "compactMap" makes a new list and leaves out every nil. A set without windows is only
        // worth showing if it is the one in use.
        let list = counts.compactMap { setup, count -> RememberedDisplays? in
            let isConnected = setup == lastSetup
            guard let names = names[setup], count > 0 || isConnected else { return nil }
            return RememberedDisplays(
                id: setup, names: names, windowCount: count, isConnected: isConnected)
        }

        // The connected set goes first, and the others are in alphabetical order.
        let sorted = list.sorted {
            $0.isConnected == $1.isConnected ? $0.name < $1.name : $0.isConnected
        }

        // Only say that something changed if it did, so that nothing is redrawn for no reason.
        if remembered != sorted { remembered = sorted }
    }

    // MARK: - What happens every two seconds

    /// Notes that the displays are changing. From now on we don't trust where the windows are.
    func displaysChanged(at time: Date = Date()) {
        changedAt = time
        changeCount += 1
        newest = nil
    }

    /// Does one round: take a photo or, if the displays have changed, put the windows back.
    func step(at time: Date = Date()) async {
        // "guard" stops here if we can't work now, or if the displays make no sense at the moment.
        let displays = displays()
        guard canWork(), let setup = DisplaySetup(displays) else { return }

        // Normally macOS warns us. But if the Mac was asleep, we can be the first to notice.
        if let lastSetup, lastSetup != setup, changedAt == nil { displaysChanged(at: time) }
        lastSetup = setup
        names[setup] = RememberedDisplays.Names(displays)

        // Whatever happens below, the settings have to show the result. "defer" does something at
        // the very end.
        defer { updateRemembered() }

        // Nothing changed, so just take the next photo.
        guard let changedAt else {
            await remember(setup, on: displays)
            return
        }

        // Something changed. Wait until it has been calm for long enough.
        guard time.timeIntervalSince(changedAt) >= Self.calmTime else { return }
        self.changedAt = nil
        await putBack(setup, on: displays)
    }

    /// Takes a photo: writes down where every window is.
    private func remember(_ setup: DisplaySetup, on displays: [Display]) async {
        let count = changeCount
        let windows = await windowManager.listWindows()
        let open = await windowManager.openWindows()

        // Looking takes a moment. If the displays changed meanwhile, this photo is no good.
        guard count == changeCount else { return }

        // The previous photo has proven to be good, so keep it. Windows that we can't see now keep
        // the place they had: "merge" only replaces the ones that are in the photo.
        if let newest { layouts[setup, default: [:]].merge(newest) { _, new in new } }

        // Forget the windows that were closed.
        layouts = layouts.mapValues { $0.filter { open.contains($0.key) } }
        waiting = waiting.filter { open.contains($0.key) }

        var places: [WindowInfo.ID: WindowPlace] = [:]

        for window in windows {
            // Was this window still waiting for its place? Then give it that now, instead of
            // writing down where it is.
            if let place = waiting.removeValue(forKey: window.id) {
                if let frame = place.frame(on: displays) {
                    _ = try? await windowManager.move(window.id, to: frame)
                    guard count == changeCount else { return }
                }
            } else {
                places[window.id] = WindowPlace(window, on: displays)
            }
        }

        newest = places
    }

    /// Puts every window back where it was with these displays.
    private func putBack(_ setup: DisplaySetup, on displays: [Display]) async {
        let count = changeCount
        let windows = await windowManager.listWindows()
        let open = await windowManager.openWindows()
        guard count == changeCount else { return }

        // Everything we remember for these displays. If they are new to us, that is nothing.
        let places = (layouts[setup] ?? [:]).filter { open.contains($0.key) }
        waiting = [:]

        for (id, place) in places {
            guard let frame = place.frame(on: displays) else { continue }

            // "try?" means: if this goes wrong, the answer is nil, and we carry on.
            let result = try? await windowManager.move(id, to: frame)

            // If the displays changed again, stop. We start over once it is calm.
            guard count == changeCount else { return }

            // It didn't work, and we can't see the window either. Try again when it shows up.
            if result != frame, !windows.contains(where: { $0.id == id }) { waiting[id] = place }
        }

        // The other windows stay where macOS put them. Only one that is too big gets smaller.
        for window in windows where places[window.id] == nil {
            guard
                window.resizeBlocker == nil, !window.isMinimized, let display = window.display,
                let frame = ScreenGeometry.shrunk(window.frame, toFit: display.visibleFrame)
            else { continue }

            _ = try? await windowManager.move(window.id, to: frame)
            guard count == changeCount else { return }
        }
    }

    /// Is someone using this Mac, and may we look at the windows? While the screen is off or
    /// locked, windows can't be moved reliably, so we wait.
    private static func macIsInUse() -> Bool {
        // macOS keeps a small list of facts about the person who is logged in. If it says nothing
        // about a lock, the screen isn't locked.
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let isLocked = session?["CGSSessionScreenIsLocked"] as? Bool ?? false

        return !isLocked && CGDisplayIsAsleep(CGMainDisplayID()) == 0
            && AccessibilityPermission.isGranted
    }
}

/// macOS runs this just before the displays change, and again after. It does so for every display,
/// so it can run many times in a row.
///
/// It stands outside the class because this part of macOS is old and can't call a function inside
/// one. "keeper" is what we handed over in `start`: the address of our LayoutKeeper.
private nonisolated func displaysWillOrDidChange(
    display: CGDirectDisplayID, flags: CGDisplayChangeSummaryFlags, keeper: UnsafeMutableRawPointer?
) {
    guard let keeper else { return }
    let layoutKeeper = Unmanaged<LayoutKeeper>.fromOpaque(keeper).takeUnretainedValue()

    // macOS calls us in the part of the app that draws the screen, the "main actor". Swift can't
    // see that by itself, so this line tells it.
    MainActor.assumeIsolated { layoutKeeper.displaysChanged() }
}
