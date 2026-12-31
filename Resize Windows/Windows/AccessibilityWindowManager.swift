// This file does the app's real work: it finds the windows of other apps and resizes them.
//
// It can't grab a window directly. It has to ask, through a part of macOS called the
// "Accessibility API". (An "API" is a set of functions that one program offers to others.) It is a
// bit like passing notes: we write "please make your window this big", macOS delivers the note,
// and the other app does it, or not. Much of the code below deals with apps that answer slowly,
// say no, or do something slightly different.
//
// If you are new here, read listWindows and resize first. The rest helps those two.

import AppKit
import ApplicationServices

/// Finds and resizes other apps' windows through the macOS Accessibility API.
///
/// Accessibility calls are synchronous messages to the other app, which means that we stand still
/// until it answers. So they run on this actor instead of the main thread, with a timeout for apps
/// that don't answer. The "main thread" is the part of the app that draws the screen: if that
/// stood still, the whole app would freeze. An "actor" is like a colleague in another room, who
/// does the slow work there, one step at a time.
actor AccessibilityWindowManager: WindowManaging {
    /// The little we need to know about an app that is running.
    private nonisolated struct RunningApp: Sendable {
        /// The number macOS gives to every running app.
        let processID: pid_t
        let name: String
    }

    /// How long we wait for an app to answer, in seconds. After that we move on.
    private static let messagingTimeout: Float = 0.5

    /// Apple's name for the question "is this window in full screen?".
    /// Has no public constant in the Accessibility headers, so we have to write it out ourselves.
    private static let fullScreenAttribute = "AXFullScreen"

    /// A window that we have found and keep an eye on.
    private struct TrackedWindow {
        /// Our "handle" on the real window. We need it to read or change anything about it.
        let element: AXUIElement

        /// Counts up with each window discovered.
        let number: Int

        /// The facts about the window that the rest of the app gets to see.
        let info: WindowInfo
    }

    /// All the windows from the last time we looked. This is a "dictionary": you look something
    /// up by its id and get the window that belongs to it.
    private var tracked: [WindowInfo.ID: TrackedWindow] = [:]

    /// Windows we found earlier that are still open, but that their app didn't mention the last time
    /// we looked. They are usually on another desktop.
    private var elsewhere: [WindowInfo.ID: TrackedWindow] = [:]

    /// The number the newest window got.
    private var lastNumber = 0

    // MARK: - Finding windows

    /// Goes through all running apps, asks each one for its windows, and makes one list of them.
    func listWindows() async -> [WindowInfo] {
        let apps = await Self.runningApps()
        let displays = await Self.displays()

        // Every window we know, whether we could see it last time or not.
        let allKnown = tracked.merging(elsewhere) { seen, _ in seen }

        // Empty collections to fill: two for ourselves, and one for the rest of the app.
        var found: [WindowInfo.ID: TrackedWindow] = [:]
        var hidden: [WindowInfo.ID: TrackedWindow] = [:]
        var windows: [WindowInfo] = []

        for app in apps {
            // Get a handle on the app, and say how long we are willing to wait for it.
            let appElement = AXUIElementCreateApplication(app.processID)
            AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)

            var appWindows: [TrackedWindow] = []

            // Ask the app for its windows. If it is too busy to answer, do what follows "else".
            guard let elements = appElement.windows else {
                // Keep a busy app's windows in the list instead of dropping them for a moment.
                let previous = tracked.filter { $0.value.info.processID == app.processID }
                found.merge(previous) { _, new in new }
                windows += previous.values.sorted { $0.number < $1.number }.map(\.info)

                // The same for its windows on other desktops.
                let other = elsewhere.filter { $0.value.info.processID == app.processID }
                hidden.merge(other) { _, new in new }

                // "continue" means: go on with the next app.
                continue
            }

            for element in elements {
                AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)

                // Is it really a window, and does it have a place and a size? If not, skip it.
                guard
                    element.string(kAXRoleAttribute) == kAXWindowRole,
                    let frame = element.frame
                else { continue }

                // If the window has no title, use an empty text.
                let title = element.string(kAXTitleAttribute) ?? ""

                // Skips the untitled helper windows some apps keep around.
                // So a window needs a title, or ("||") it has to be an ordinary, standard one.
                guard
                    !title.isEmpty
                        || element.string(kAXSubroleAttribute) == kAXStandardWindowSubrole
                else { continue }

                // Have we seen this window before? If not, give it the next number.
                let known = allKnown.first { CFEqual($0.value.element, element) }
                if known == nil { lastNumber += 1 }

                // Write down everything about it.
                let info = WindowInfo(
                    // A window we know keeps its id. That way it also stays selected in the list.
                    // A new one gets a new random id.
                    id: known?.key ?? UUID(),
                    processID: app.processID,
                    appName: app.name,
                    title: title,
                    frame: frame,
                    display: ScreenGeometry.display(for: frame, in: displays),
                    isMinimized: element.bool(kAXMinimizedAttribute),
                    isFullScreen: element.bool(Self.fullScreenAttribute),
                    isResizable: element.isSettable(kAXSizeAttribute)
                )

                let window = TrackedWindow(
                    element: element, number: known?.value.number ?? lastNumber, info: info)
                found[info.id] = window
                appWindows.append(window)
            }

            // Did the app leave out a window we know? Unless that window was closed, keep it, so that
            // we recognize it when it comes back.
            for (id, window) in allKnown
            where window.info.processID == app.processID && found[id] == nil {
                if !window.element.isClosed { hidden[id] = window }
            }

            // Apps report their windows front to back. Sorting by discovery instead keeps the
            // list from reshuffling whenever the user switches windows.
            windows += appWindows.sorted { $0.number < $1.number }.map(\.info)
        }

        // Remember what we found for next time. Windows that were closed drop out here.
        tracked = found
        elsewhere = hidden
        return windows
    }

    /// The ids of all windows that were open the last time we looked, on any desktop.
    func openWindows() async -> Set<WindowInfo.ID> {
        Set(tracked.keys).union(elsewhere.keys)
    }

    // MARK: - Resizing a window

    /// Gives a window a new size and answers with the size it really got.
    /// "throw" means: stop here and report what went wrong.
    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize {
        // Step 1: check that it is possible at all.
        // Find the window. If it doesn't tell us where it is, it was probably closed.
        guard let window = tracked[id]?.element, let current = window.frame else {
            throw WindowError.windowClosed
        }

        // A window in full screen has no size of its own to change.
        guard !window.bool(Self.fullScreenAttribute) else { throw WindowError.fullScreen }
        guard window.isSettable(kAXSizeAttribute) else { throw WindowError.notResizable }

        // Step 2: if the window is shrunk into the Dock, bring it back out.
        // "_ =" means that we ignore the answer. We carry on even if this doesn't work.
        if window.bool(kAXMinimizedAttribute) {
            _ = window.setMinimized(false)
        }

        // Step 3: prepare the sum for where the window should go.
        let display = ScreenGeometry.display(for: current, in: await Self.displays())

        // A small helper that is only used below. The "origin" is the window's top-left corner.
        func origin(for size: CGSize) -> CGPoint? {
            guard let display else { return nil }
            return ScreenGeometry.frame(
                for: size, near: current.origin, in: display.visibleFrame, centered: centered
            ).origin
        }

        // Step 4: move the window and resize it.
        // Move the window to where the new size belongs before resizing it: many apps clamp a
        // resize to the space right of and below the window, so it wouldn't get big enough. The
        // second attempt is for apps that were still moving when the first resize arrived.
        var final = current

        // "0..<2" counts 0, 1. So this happens twice at most.
        for _ in 0..<2 {
            if let origin = origin(for: size) { _ = window.setPosition(origin) }
            let result = window.setSize(size)
            guard result == .success else { throw WindowError.refused(code: result.rawValue) }

            // Wait until the window has settled. If it has the right size, we don't need a second
            // attempt. "break" leaves the loop.
            final = try await settledFrame(of: window, target: size)
            if Resolution(final.size) == Resolution(size) { break }
        }

        // Step 5: tidy up.
        // The app may have picked another size or moved, so place the window again.
        if let origin = origin(for: final.size), origin != final.origin {
            _ = window.setPosition(origin)
        }

        return final.size
    }

    // MARK: - Moving a window

    /// Puts a window in an exact place with an exact size, and answers with where it ended up.
    func move(_ id: WindowInfo.ID, to frame: CGRect) async throws -> CGRect {
        // "??" means: if it isn't in the first collection, look in the second.
        guard let window = (tracked[id] ?? elsewhere[id])?.element, let current = window.frame
        else { throw WindowError.windowClosed }

        // Already there? Then leave it alone.
        guard current != frame else { return current }
        guard !window.bool(Self.fullScreenAttribute) else { throw WindowError.fullScreen }

        // If the window can't be resized, we can still put it in the right place.
        let canResize = window.isSettable(kAXSizeAttribute)
        let size = canResize ? frame.size : current.size
        var final = current

        // Move first and then resize, twice at most, for the same reasons as in `resize` above.
        for _ in 0..<2 {
            let result = window.setPosition(frame.origin)
            guard result == .success else { throw WindowError.refused(code: result.rawValue) }
            if canResize { _ = window.setSize(size) }

            final = try await settledFrame(of: window, target: size)
            if final.origin == frame.origin, Resolution(final.size) == Resolution(size) { break }
        }

        // Resizing can push a window aside, so check its place once more.
        if final.origin != frame.origin {
            _ = window.setPosition(frame.origin)
            final = window.frame ?? final
        }

        return final
    }

    // MARK: - Helper

    /// Waits until the window has the size we asked for, but not longer than about half a second.
    /// Some apps resize asynchronously or animate, so give them a moment to reach the target.
    private func settledFrame(of window: AXUIElement, target: CGSize) async throws -> CGRect {
        // Look up to 10 times.
        for _ in 0..<10 {
            if let frame = window.frame, Resolution(frame.size) == Resolution(target) {
                return frame
            }

            // Not there yet. Wait 50 million nanoseconds, which is a twentieth of a second.
            try await Task.sleep(nanoseconds: 50_000_000)
        }

        // It never got there. Answer with the size it has now, whatever that is.
        guard let frame = window.frame else { throw WindowError.windowClosed }
        return frame
    }

    // MARK: - Asking macOS about apps and displays

    // "@MainActor" sends these back to the part of the app that draws the screen, because
    // that is where macOS wants to be asked about such things.

    /// Apps that appear in the Dock. This app is left out: it has no reason to resize itself,
    /// and its own Accessibility calls would have to run on the main thread.
    @MainActor
    private static func runningApps() -> [RunningApp] {
        // The list goes through three steps. "$0" is the item being looked at.
        NSWorkspace.shared.runningApplications

            // 1. Keep only ordinary apps ("regular"), except this one and any that have quit.
            .filter { $0.activationPolicy == .regular && $0 != .current && !$0.isTerminated }

            // 2. From each one, keep only its number and its name.
            .map {
                RunningApp(
                    processID: $0.processIdentifier,
                    name: $0.localizedName ?? String(localized: "Unknown app"))
            }

            // 3. Sort them by name. If two have the same name, the lower number goes first, so
            //    that the order is always the same.
            .sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame
                    ? $0.processID < $1.processID : order == .orderedAscending
            }
    }

    /// All the displays that are connected to the Mac.
    @MainActor
    static func displays() -> [Display] {
        // The first screen is always the primary one, which defines the coordinate origin: the
        // place that all the others are measured from.
        guard let primary = NSScreen.screens.first else { return [] }

        // "map" does the same thing to every item in a list. Here it turns each display's
        // rectangles the right way up. See ScreenGeometry.swift for why that is needed.
        let displays = NSScreen.screens.map {
            Display(
                id: displayID(of: $0),
                name: $0.localizedName,
                isBuiltIn: displayNumber(of: $0).map { CGDisplayIsBuiltin($0) != 0 } ?? false,
                frame: ScreenGeometry.flipped($0.frame, primaryDisplayHeight: primary.frame.height),
                visibleFrame: ScreenGeometry.flipped(
                    $0.visibleFrame, primaryDisplayHeight: primary.frame.height))
        }

        // The Debug menu can pretend that a monitor was connected or disconnected.
        #if DEBUG
        return DebugOptions.shared.pretend(displays)
        #else
        return displays
        #endif
    }

    /// A code that belongs to this display and stays the same when it is connected again. It is
    /// empty if there is none.
    @MainActor
    private static func displayID(of screen: NSScreen) -> String {
        // macOS numbers the displays, but it can hand out other numbers next time. So use that
        // number only to ask for the lasting code.
        guard
            let number = displayNumber(of: screen),
            let code = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        else { return "" }

        return CFUUIDCreateString(nil, code) as String
    }

    /// The number macOS uses for this display right now, or nil if it doesn't really exist.
    @MainActor
    private static func displayNumber(of screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let number = screen.deviceDescription[key] as? CGDirectDisplayID

        // 0 stands for a pretend display.
        return number == 0 ? nil : number
    }
}
