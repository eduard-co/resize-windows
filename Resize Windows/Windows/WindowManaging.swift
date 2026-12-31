// This file describes things without doing them: what a display is, what we know about a window,
// what can go wrong, and what a "window manager" must be able to do. The one that does the real
// work is in AccessibilityWindowManager.swift.
//
// You will see "nonisolated" and "Sendable" a lot here. The app can do several things at the same
// time, and these two words say that the values below are safe to use from any of them.

import CoreGraphics
import Foundation

/// One display (a screen that is connected to the Mac).
/// A "struct" is a small bundle of values that belong together.
/// "CGRect" is a rectangle: a place and a size.
nonisolated struct Display: Hashable, Sendable {
    /// A code that stays the same when the display is disconnected and connected again. It is empty
    /// if macOS doesn't know the display.
    var id = ""

    /// The name macOS shows for it, such as "Built-in Retina Display".
    var name = ""

    /// Is it the MacBook's own screen?
    var isBuiltIn = false

    /// The whole display.
    let frame: CGRect

    /// The part left over by the menu bar and Dock.
    let visibleFrame: CGRect
}

/// Everything we know about one window of another app.
///
/// It is a snapshot, like a photo: it shows how the window was when we looked. If the window
/// changes, this doesn't change with it. We just take a new one.
nonisolated struct WindowInfo: Identifiable, Hashable, Sendable {
    /// A name tag we give the window, to tell it apart from others. A "UUID" is a long random
    /// code. Stays the same between scans for as long as the window exists.
    let id: UUID

    /// The number macOS gives to the running app that the window belongs to.
    let processID: pid_t

    /// The name of that app, such as "Safari".
    let appName: String

    /// The text in the window's title bar. It can be empty.
    let title: String

    /// Where the window is and how big it is.
    /// In the coordinates `ScreenGeometry` describes, like the display.
    let frame: CGRect

    /// The display the window is on. The "?" means that we may not know it.
    let display: Display?

    /// Is it shrunk into the Dock?
    let isMinimized: Bool

    /// Does it fill the whole screen, with nothing around it?
    let isFullScreen: Bool

    /// Does its app allow it to be resized?
    let isResizable: Bool

    /// Just the size, without the place.
    var size: CGSize { frame.size }

    /// True if this size is too big for the display the window is on.
    func isLargerThanScreen(_ resolution: Resolution) -> Bool {
        // If we know the display, check whether the size does not ("!") fit in its free space.
        // If we don't know it, "?? false" makes the answer no.
        display.map { !resolution.fits(in: $0.visibleFrame.size) } ?? false
    }

    /// Where the window would be with another size, or nil (nothing) if it wouldn't change.
    func frame(resizedTo resolution: Resolution, centered: Bool) -> CGRect? {
        // "guard" stops here if the window can't be resized, already has that size, or is on a
        // display we don't know.
        guard resizeBlocker == nil, resolution != Resolution(size), let display else { return nil }

        return ScreenGeometry.frame(
            for: resolution.size, near: frame.origin, in: display.visibleFrame, centered: centered)
    }

    /// Why the window can't be resized, if it can't.
    /// If nothing stands in the way, the answer is "nil", which means "nothing".
    var resizeBlocker: WindowError? {
        if isFullScreen { return .fullScreen }
        if !isResizable { return .notResizable }
        return nil
    }

    /// The title to show to people. If the window has none, use "Untitled window" instead, in the
    /// language of the person's Mac. "a ? b : c" means: if a, then b, otherwise c.
    var displayTitle: String { title.isEmpty ? String(localized: "Untitled window") : title }
}

/// Everything that can go wrong when we resize a window.
/// An "enum" is a fixed list of choices.
nonisolated enum WindowError: LocalizedError, Equatable {
    case windowClosed
    case fullScreen
    case notResizable

    /// The app said no. The code is a number from macOS that says why, which helps when someone
    /// reports a problem.
    case refused(code: Int32)

    /// The sentence that people see for each of them.
    /// "String(localized:)" looks it up in the language of the person's Mac.
    var errorDescription: String? {
        // "switch" looks at which choice we have and picks the one that matches.
        switch self {
        case .windowClosed:
            return String(localized: "That window is no longer open.")
        case .fullScreen:
            return String(
                localized: "That window is in full screen. Leave full screen first, then try again.")
        case .notResizable:
            return String(localized: "The app doesn't allow that window to be resized.")
        case .refused(let code):
            // As text, so that the number isn't formatted for the language.
            return String(localized: "The app refused to resize the window (error \(String(code))).")
        }
    }
}

/// What a window manager must be able to do.
///
/// A "protocol" is like a job description: it says what has to be done, but not how. The rest of
/// the app only relies on this list. So we could swap the real window manager for a pretend one,
/// for example in a test, and nothing else would have to change.
///
/// "async" means that the answer can take a moment. "throws" means that it can go wrong.
nonisolated protocol WindowManaging: Sendable {
    /// Finds all the windows that are open right now.
    func listWindows() async -> [WindowInfo]

    /// Resizes a window and returns the size it ended up with, which can differ from the
    /// requested one because apps enforce their own minimum, maximum and step sizes.
    /// With `centered`, the window also ends up in the middle of its display.
    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize

    /// The ids of all windows that are still open, as far as we know. That includes windows that
    /// `listWindows` found before but can't see now, because they are on another desktop.
    func openWindows() async -> Set<WindowInfo.ID>

    /// Puts a window in an exact place with an exact size, and returns where it ended up. Unlike
    /// `resize`, this leaves a window that is shrunk into the Dock there.
    func move(_ id: WindowInfo.ID, to frame: CGRect) async throws -> CGRect
}
