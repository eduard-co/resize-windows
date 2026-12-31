// This file adds to the menus at the top of the screen, next to the Apple logo. The app gets its
// own "Resize" menu, with the same sizes as the main window, "Settings…" in the app menu, and two links
// under "Help".
//
// The small icon near the clock opens something else. See MenuBarController.swift.

import SwiftUI

/// The app's own menus at the top of the screen.
/// "Commands" is SwiftUI's word for things in those menus.
struct AppCommands: Commands {
    /// The app's shared memory. "@ObservedObject" means: when something in it changes, update the
    /// menus too.
    @ObservedObject var model: AppModel

    /// The AppDelegate in MyApp.swift, which opens the app's windows.
    let appDelegate: AppDelegate

    /// A tool that SwiftUI lends us for opening one of the app's windows.
    @Environment(\.openWindow) private var openWindow

    /// The menus we add or change.
    var body: some Commands {
        // The menus are made at every start, also when the main window stays closed. So this is a
        // good place to show the rest of the app how to open that window. "let _" means that we
        // don't need an answer.
        let _ = appDelegate.rememberHowToOpen { openWindow(id: MyApp.mainWindowID) }

        // "Settings…" in the menu with the app's name. Command-comma does the same in every app.
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { appDelegate.openSettings() }
                .keyboardShortcut(",", modifiers: .command)
        }

        // Our own menu. What is in it is described further down.
        CommandMenu(Self.resizeMenuName) { ResizeMenu(model: model) }

        // Replace what is normally in the Help menu with two links to our page on GitHub.
        CommandGroup(replacing: .help) {
            Link("Resize Windows Documentation", destination: Self.repository("#readme"))
            Link("Report a Problem", destination: Self.repository("/issues/new"))
        }

        // The Debug build, the version for developers, has one more menu.
        #if DEBUG
        DebugCommands()
        #endif
    }

    /// The name of the Resize menu at the top of the screen.
    ///
    /// In English, "Resize" can name a menu or tell the app to do something. Other languages use
    /// two different words: in Romanian the menu is "Redimensionare" and the button
    /// "Redimensionați". So the menu gets its own label in the translation file, `resizeMenuName`,
    /// instead of sharing the button's. `defaultValue` is the English text, and `comment` is a hint
    /// for translators.
    private static var resizeMenuName: String {
        String(localized: "resizeMenuName", defaultValue: "Resize", comment: "Name of a menu, a noun")
    }

    /// Makes a link to a part of our page on GitHub. The start of the address is always the same,
    /// so only the last bit has to be given.
    private static func repository(_ suffix: String) -> URL {
        URL(string: "https://github.com/eduard-co/resize-windows" + suffix)!
    }
}

/// What is in the Resize menu. It resizes the window selected in the list.
private struct ResizeMenu: View {
    @ObservedObject var model: AppModel

    /// The custom size that was last typed in the main window. "@AppStorage" keeps it on the Mac,
    /// so it is still there tomorrow. The main window uses the same names, so both share it.
    @AppStorage("customWidth") private var customWidth = ""
    @AppStorage("customHeight") private var customHeight = ""

    /// The items in the menu, from top to bottom.
    var body: some View {
        // First, which window will be resized. This is only text and can't be clicked.
        Text(selectionTitle)

        // A thin line.
        Divider()

        // "ForEach" makes one item for everything in a list. Here: a submenu for each shape
        // (4:3, 16:9 and 16:10) with that shape's sizes inside, and one for the person's own sizes.
        ForEach(model.sizes.groups) { group in
            Menu(group.title) {
                ForEach(model.sizes.sizes(in: group)) { sizeItem($0) }
            }
        }

        // The custom size, but only if what was typed is a proper size.
        if let custom = Resolution(width: customWidth, height: customHeight) {
            sizeItem(custom, isCustom: true)
        }

        Divider()

        // The setting for centering windows. The "$" connects the two both ways: the menu shows
        // the setting, and clicking it changes the setting.
        Toggle("Center Windows When Resizing", isOn: $model.centersWindows)
    }

    /// The text at the top: the app and the window that is selected, or a hint to select one.
    private var selectionTitle: String {
        // "guard" checks that something is true. If it isn't, we do what comes after "else".
        guard let window = model.selectedWindow else {
            return String(localized: "Select a window in the list first")
        }

        let title = window.displayTitle

        // Some windows have very long titles. After 40 letters we cut them off and add "…".
        return "\(window.appName): \(title.count > 40 ? title.prefix(40) + "…" : title)"
    }

    /// True if clicking a size would work right now.
    private var canResize: Bool {
        // We need the permission, nothing else may be busy resizing ("!" means "not"), and a
        // window has to be selected.
        guard model.hasPermission, !model.isResizing, let window = model.selectedWindow else {
            return false
        }

        // And nothing about the window itself may stand in the way, such as full screen.
        // "nil" means "nothing".
        return window.resizeBlocker == nil
    }

    /// Makes the menu item for one size.
    /// A toggle, because that is how a menu item gets a checkmark.
    private func sizeItem(_ resolution: Resolution, isCustom: Bool = false) -> some View {
        let window = model.selectedWindow

        // Does the window have this size already? Then this item gets the checkmark.
        // "?? false" means: if there is no window, the answer is no.
        let isCurrent = window.map { Resolution($0.size) == resolution } ?? false
        let isTooBig = window?.isLargerThanScreen(resolution) ?? false

        // A toggle needs to know two things: is it on, and what to do when it is clicked.
        let isOn = Binding(
            get: { isCurrent },
            set: { _ in
                // Resizing takes a moment. "Task" starts it on the side, so that the app doesn't
                // freeze, and "await" waits for it there.
                if !isCurrent { Task { await model.resizeSelectedWindow(to: resolution) } }
            })

        // Put the text together, such as "Custom: 3000 × 2000 (larger than screen)".
        var label = resolution.label
        if isCustom { label = String(localized: "Custom: \(label)") }
        if isTooBig { label = String(localized: "\(label) (larger than screen)") }
        return Toggle(label, isOn: isOn)

            // Turn it gray when it can't be used.
            .disabled(!canResize)
    }
}
