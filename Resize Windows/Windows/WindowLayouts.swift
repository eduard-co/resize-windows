// This file describes where windows were, so that they can go back there later. It only remembers
// and does sums. LayoutKeeper.swift decides when to write something down and when to use it.
//
// The idea: every combination of displays gets its own list of places. One list for the MacBook
// alone, another for the MacBook with a monitor at the desk, and so on.

import CoreGraphics

/// Which displays are connected right now. This is what we look the places up by.
///
/// A "struct" is a small bundle of values that belong together. "Hashable" means that it can be
/// used to look something up. "nonisolated" means that any part of the app may use it.
nonisolated struct DisplaySetup: Hashable, Sendable {
    /// The size of each display, by the display's id.
    ///
    /// The size is part of it, because a place on a big screen may make no sense on the same screen
    /// with a lower resolution. How the displays are arranged isn't: moving one from the left to the
    /// right of the other doesn't matter to the windows on it.
    private let sizes: [String: CGSize]

    /// Makes one from the displays that macOS tells us about. The answer is "nil", which means
    /// "nothing", if we can't rely on them.
    init?(_ displays: [Display]) {
        // While displays are being switched, macOS can report none at all, or a pretend one that
        // has no id. Then it is better to wait.
        guard !displays.isEmpty, displays.allSatisfy({ !$0.id.isEmpty }) else { return nil }

        // Two displays with the same id shouldn't exist. If they do, keep the first.
        sizes = Dictionary(displays.map { ($0.id, $0.frame.size) }) { first, _ in first }
    }
}

/// One set of displays, the way the settings show it.
nonisolated struct RememberedDisplays: Identifiable, Equatable, Sendable {
    /// What the displays are called.
    struct Names: Equatable, Sendable {
        /// All names in one text, such as "Built-in Retina Display + Studio Display".
        let text: String

        /// Is this the MacBook's own screen and nothing else?
        let isOnlyBuiltIn: Bool

        /// Puts the names together. The MacBook's own screen goes first.
        init(_ displays: [Display]) {
            let sorted = displays.sorted {
                $0.isBuiltIn == $1.isBuiltIn ? $0.name < $1.name : $0.isBuiltIn
            }

            text = sorted.map(\.name).joined(separator: " + ")
            isOnlyBuiltIn = displays.allSatisfy(\.isBuiltIn)
        }
    }

    /// Which displays these are. It also tells one row in the settings apart from another.
    let id: DisplaySetup

    /// Their names.
    let names: Names

    /// How many windows have a place in this set.
    let windowCount: Int

    /// Are these the displays that are connected right now?
    let isConnected: Bool

    /// Two shortcuts, so that nobody has to write "names" in between.
    var name: String { names.text }
    var isOnlyBuiltIn: Bool { names.isOnlyBuiltIn }
}

/// Where one window was: on which display, where on that display, and how big.
nonisolated struct WindowPlace: Hashable, Sendable {
    /// The id of the display.
    private let displayID: String

    /// How far the window's top-left corner is from the display's top-left corner.
    /// We measure from there because the display itself can end up somewhere else.
    private let offset: CGPoint

    /// How big the window was.
    private let size: CGSize

    /// Writes down where a window is now. The answer is nil if there is no place worth keeping.
    init?(_ window: WindowInfo, on displays: [Display]) {
        // In full screen or in the Dock, a window isn't in its normal place.
        guard !window.isFullScreen, !window.isMinimized, let display = window.display else {
            return nil
        }

        // If an app was too busy to answer, we get what it said last time. That can be about a
        // display that is gone or has moved since then, so check that it is still there.
        guard displays.contains(where: { $0.id == display.id && $0.frame == display.frame }) else {
            return nil
        }

        displayID = display.id
        offset = CGPoint(
            x: window.frame.minX - display.frame.minX,
            y: window.frame.minY - display.frame.minY)
        size = window.frame.size
    }

    /// The same place, measured the way macOS wants it, or nil if the display isn't connected.
    func frame(on displays: [Display]) -> CGRect? {
        guard let display = displays.first(where: { $0.id == displayID }) else { return nil }

        return CGRect(
            x: display.frame.minX + offset.x, y: display.frame.minY + offset.y,
            width: size.width, height: size.height)
    }
}
