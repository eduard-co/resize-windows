// This file is the app's memory and its brain. It remembers which windows are open, which one is
// picked and how the last resize went. It also decides what happens when someone clicks a size.
//
// It doesn't draw anything: that is the job of the files in the Views folder, which look at this
// one and show what they find. It doesn't touch other apps' windows either: it asks the "window
// manager" in the Windows folder to do that. So this file sits in the middle, between the two.

import Combine
import Foundation

/// The one shared memory of the app.
///
/// A "class" is something that everyone shares, so all parts of the app see the same values.
/// "ObservableObject" lets the screen watch it. Whenever something marked "@Published" changes,
/// the parts of the screen that use it are drawn again by themselves.
///
/// "@MainActor" keeps this in the part of the app that draws the screen. An app can do several
/// things at once, and this rule stops two of them from changing the same value at the same time.
@MainActor
final class AppModel: ObservableObject {
    /// How the last resize went, with a text to show.
    /// An "enum" is a fixed list of choices, and this is always exactly one of them.
    enum Status: Equatable {
        /// It worked.
        case success(String)

        /// It worked, but the window got a different size than we asked for.
        case warning(String)

        /// It didn't work.
        case failure(String)
    }

    // MARK: - What the app remembers

    // "private(set)" means: everyone may look at this, but only this file may change it.

    /// Are we allowed to see and resize other apps' windows?
    @Published private(set) var hasPermission = AccessibilityPermission.isGranted

    /// All the windows we found. The list starts out empty.
    @Published private(set) var windows: [WindowInfo] = []

    /// Have we looked for windows at least once? Until then, an empty list doesn't mean that
    /// there are no windows. It only means that we don't know yet.
    @Published private(set) var hasScanned = false

    /// Are we resizing a window right now?
    @Published private(set) var isResizing = false

    /// The message about the last resize. The "?" means there may be none.
    @Published private(set) var status: Status?

    /// Which window is picked in the list, if any.
    @Published var selection: WindowInfo.ID? {
        // "didSet" runs right after the value changes. When another window is picked, the message
        // about the old one no longer makes sense, so remove it. "nil" means "nothing".
        didSet { if selection != oldValue { status = nil } }
    }

    /// Should windows be put in the middle of the screen when they are resized?
    /// Applies to every window and is remembered between launches.
    @Published var centersWindows: Bool {
        // UserDefaults is where an app keeps its settings. Save every change there right away.
        didSet { UserDefaults.standard.set(centersWindows, forKey: Self.centersWindowsKey) }
    }

    /// The name under which that setting is saved.
    private static let centersWindowsKey = "centersWindows"

    /// Should windows go back to where they were when a monitor is connected or disconnected?
    /// Also remembered between launches. The places themselves are not.
    @Published var remembersLayouts: Bool {
        didSet {
            UserDefaults.standard.set(remembersLayouts, forKey: Self.remembersLayoutsKey)
            updateLayoutKeeper()
        }
    }

    /// The name under which that setting is saved.
    private static let remembersLayoutsKey = "remembersLayouts"

    /// The helper that remembers the places and puts the windows back. The settings show what it
    /// remembers.
    let layoutKeeper: LayoutKeeper

    /// The sizes to show: the ready-made ones without those that were turned off, and the person's
    /// own. People change it in the settings, and every change is saved right away.
    @Published var sizes: SizeList {
        didSet { if sizes != oldValue { sizeStorage.save(sizes) } }
    }

    /// The helper that saves those sizes.
    private let sizeStorage: SizeStorage

    /// The helper that finds and resizes the real windows.
    /// See WindowManaging.swift for what it can do, and AccessibilityWindowManager.swift for how.
    private let windowManager: any WindowManaging

    /// Sets everything up when the app starts. Normally this uses the real window manager, but
    /// a test could pass in a pretend one instead.
    init(
        windowManager: any WindowManaging = AccessibilityWindowManager(),
        sizeStorage: SizeStorage = SizeStorage()
    ) {
        self.windowManager = windowManager
        self.sizeStorage = sizeStorage
        layoutKeeper = LayoutKeeper(windowManager: windowManager)

        // Read the saved setting. "?? true" means: if nothing was saved yet, use true.
        centersWindows = UserDefaults.standard.object(forKey: Self.centersWindowsKey) as? Bool ?? true

        // This one is off until someone turns it on. "bool" answers false if nothing was saved.
        remembersLayouts = UserDefaults.standard.bool(forKey: Self.remembersLayoutsKey)

        // Read the saved sizes, and make sure that the Safari button has the same ones.
        sizes = sizeStorage.load()
        sizeStorage.share(sizes)
    }

    /// Starts or stops remembering where windows are, depending on the setting. The app also calls
    /// this once when it opens.
    func updateLayoutKeeper() {
        if remembersLayouts { layoutKeeper.start() } else { layoutKeeper.stop() }
    }

    /// Everything we know about the window that is picked, or nil if none is.
    /// It goes through the list and takes the first window whose id matches.
    var selectedWindow: WindowInfo? { windows.first { $0.id == selection } }

    // MARK: - What the app does

    // "async" marks work that can take a while. Where you see "await", this work waits, but the
    // rest of the app carries on, so nothing freezes.

    /// Checks every second whether the person has given us permission, and stops once they have.
    /// macOS sends no notification when the permission changes, so check until it is granted.
    func waitForPermission() async {
        // Repeat until we are told to stop, for example because the window was closed.
        while !Task.isCancelled {
            hasPermission = AccessibilityPermission.isGranted
            if hasPermission { return }

            // Take a break. A nanosecond is a billionth of a second, so this is one second.
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    /// Checks every second whether we still have permission, for as long as the settings show it.
    /// Unlike the function above, this one doesn't stop once the answer is yes.
    func watchPermission() async {
        while !Task.isCancelled {
            let isGranted = AccessibilityPermission.isGranted
            if hasPermission != isGranted { hasPermission = isGranted }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Looks for windows again every second, so that the list is always right.
    /// Keeps the list up to date until cancelled. Pauses while nobody can see it.
    ///
    /// The main window and the menu bar pop-up each run this. "isVisible" is a question that they
    /// answer themselves: can anyone see you right now?
    func watchWindows(while isVisible: () -> Bool) async {
        while !Task.isCancelled {
            // Don't look in the middle of a resize: the window would have a halfway size.
            if isVisible(), !isResizing { await refresh() }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    /// Looks once at which windows are open and updates the list.
    /// Only publishes what changed, so that a scan that finds nothing new doesn't redraw the UI.
    /// "UI" is short for user interface: everything you see and click.
    private func refresh() async {
        // The person can also take the permission away again, so check it every time.
        let isGranted = AccessibilityPermission.isGranted
        if hasPermission != isGranted { hasPermission = isGranted }

        // Without it there is nothing more to do here.
        guard isGranted else { return }

        // Ask the window manager for all windows, and wait for its answer.
        let found = await windowManager.listWindows()
        if windows != found { windows = found }
        if !hasScanned { hasScanned = true }

        // If the picked window is no longer in the list, it was closed. Then nothing is picked.
        if selection != nil, selectedWindow == nil { selection = nil }
    }

    /// Gives the picked window a new size. This is what happens when someone clicks a size.
    func resizeSelectedWindow(to resolution: Resolution) async {
        // Stop if no window is picked, or if we are still busy with the last click.
        guard let window = selectedWindow, !isResizing else { return }
        isResizing = true

        // "defer" means: do this at the very end, whatever happens in between. That way we can't
        // forget to say that we are done.
        defer { isResizing = false }

        let outcome: Status

        // "do" tries something that can go wrong. If it does, we jump to "catch" below.
        do {
            // Ask the window manager to resize the window. It answers with the size the window
            // really has now, because some apps don't do exactly what we ask.
            let actual = Resolution(
                try await windowManager.resize(
                    window.id, to: resolution.size, centered: centersWindows))

            // Is that the size we wanted? "a ? b : c" means: if a, then b, otherwise c.
            // "String(localized:)" looks the text up in the language of the person's Mac.
            outcome = actual == resolution
                ? .success(String(localized: "Resized to \(actual.label)."))
                : .warning(
                    String(localized: """
                        Asked for \(resolution.label), but the window settled at \(actual.label).
                        """))
        } catch {
            // It went wrong. The error itself knows a sentence that explains why.
            outcome = .failure(error.localizedDescription)
        }

        // Look at the windows again, so that the list shows the new size.
        await refresh()

        // Don't show the result under a window the user picked in the meantime.
        if selection == window.id || selection == nil { status = outcome }
    }
}
