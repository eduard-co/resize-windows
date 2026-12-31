// Opens the settings window and keeps it in order. What is in its three tabs is in the folder
// Views/Settings.
//
// SwiftUI has a ready-made settings window, but it can only be opened from inside another SwiftUI
// window. Our menu bar icon has to open it too, also when no window is open. So this file uses
// AppKit, Apple's older toolkit for Mac apps.

import AppKit
import SwiftUI

/// The settings window. There is one of these for the whole app.
final class SettingsWindow: NSObject, NSWindowDelegate {
    /// The name that tells this window apart from the main window. People never see it.
    static let identifier = NSUserInterfaceItemIdentifier("settings")

    /// The app's shared memory, which the tabs show and change.
    private let model: AppModel

    /// The window itself. It only exists while it is open.
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    /// Shows the window and brings it to the front.
    func show() {
        // Without a Dock icon the app can't fully come to the front, so bring that back first.
        NSApp.setActivationPolicy(.regular)
        NSApp.unhide(nil)

        // Use the window that is open already, or make one. "??" means: or else.
        let window = window ?? makeWindow()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Makes the window with its three tabs.
    private func makeWindow() -> NSWindow {
        let tabs = SettingsTabs(model: model)
        let window = NSWindow(contentViewController: tabs)
        window.identifier = Self.identifier

        // It has a title bar and can be closed. Shrinking it into the Dock or making it bigger isn't
        // possible, as in Apple's own apps.
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference

        // We keep the window ourselves, so macOS must not throw it away when it closes.
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    /// macOS calls this when the window is about to close. Letting go of the window also stops the
    /// tabs from checking things in the background.
    func windowWillClose(_ notification: Notification) {
        // "async" means: do this in a moment. The window is still needed to finish closing.
        DispatchQueue.main.async { [weak self] in self?.window = nil }
    }
}

/// The three tabs, with a row of buttons at the top to switch between them.
private final class SettingsTabs: NSTabViewController {
    /// The name under which the last tab is saved, so that the window opens with it next time.
    private static let lastTabKey = "settingsTab"

    /// Makes the three tabs.
    init(model: AppModel) {
        super.init(nibName: nil, bundle: nil)

        // Read this first, because adding the tabs below changes it.
        let lastTab = UserDefaults.standard.integer(forKey: Self.lastTabKey)

        // Show the tabs as buttons with a picture, in the bar at the top.
        tabStyle = .toolbar

        add(GeneralSettings(), title: String(localized: "General"), symbol: "gearshape", model)
        add(SizeSettings(), title: String(localized: "Sizes"), symbol: "aspectratio", model)
        add(DisplaySettings(keeper: model.layoutKeeper), title: String(localized: "Displays"),
            symbol: "display", model)

        // A saved number could be too big, for example from another version of the app.
        selectedTabViewItemIndex = min(max(lastTab, 0), tabViewItems.count - 1)
    }

    /// AppKit asks for this one too, but only for windows that were drawn in Xcode.
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    /// Adds one tab. A "hosting controller" lets a SwiftUI view live inside an AppKit window.
    private func add(_ view: some View, title: String, symbol: String, _ model: AppModel) {
        let page = NSHostingController(rootView: view.environmentObject(model))

        // The window gets exactly as big as the tab, and its title is the name of the tab.
        page.sizingOptions = .preferredContentSize
        page.title = title

        let tab = NSTabViewItem(viewController: page)
        tab.label = title
        tab.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        addTabViewItem(tab)
    }

    /// macOS calls this after someone picks a tab. Remember which one it was.
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)

        // While the window is still being made, this also runs for the first tab.
        guard isViewLoaded, view.window != nil else { return }
        UserDefaults.standard.set(selectedTabViewItemIndex, forKey: Self.lastTabKey)
    }
}
