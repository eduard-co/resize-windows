// The Debug menu at the top of the screen. It is only in the Debug build, the version for
// developers. This file only describes the menu: DebugOptions.swift does the work.
//
// Its texts are in English only. They are written as ordinary text, a "String", so that Xcode
// doesn't put them in the list of texts to translate.

#if DEBUG
import SwiftUI

/// Adds the menu. "Commands" is SwiftUI's word for things in the menus at the top of the screen.
struct DebugCommands: Commands {
    var body: some Commands {
        // "verbatim" means: exactly this text, in every language.
        CommandMenu(Text(verbatim: "Debug")) { DebugMenu() }
    }
}

/// What is in the menu, from top to bottom.
private struct DebugMenu: View {
    /// Everything we can pretend. When it changes, the checkmarks change too.
    @ObservedObject private var options = DebugOptions.shared

    /// The names in the menu, as ordinary text.
    private let logName = "Show Live Log"
    private let displaysName = "Pretend Displays"
    private let realName = "The Real Displays"
    private let extraName = "One More Monitor Plugged In"
    private let permissionName = "Show Permission Screen"
    private let languageName = "Language (Starts the App Again)"
    private let macLanguageName = "Same as the Mac"
    private let resetName = "Reset All Settings and Start Again"

    var body: some View {
        // The shortcut is Option-Command-L.
        Button(logName) { DebugLogWindow.show() }
            .keyboardShortcut("l", modifiers: [.command, .option])

        Divider()

        Menu(displaysName) {
            choice(realName, isOn: options.pretence == .nothing) { options.change(to: .nothing) }
            choice(extraName, isOn: options.pretence == .extraMonitor) {
                options.change(to: .extraMonitor)
            }

            // With only one display there is nothing to unplug.
            if options.realDisplays.count > 1 {
                ForEach(options.realDisplays) { display in
                    choice(
                        "\(display.name) Unplugged",
                        isOn: options.pretence == .unplugged(display.id)
                    ) { options.change(to: .unplugged(display.id)) }
                }
            }
        }

        // The "$" connects the two both ways: the menu shows the value, and clicking changes it.
        Toggle(permissionName, isOn: $options.showsPermissionScreen)

        Menu(languageName) {
            let picked = DebugOptions.pickedLanguage
            choice(macLanguageName, isOn: picked == nil) { DebugOptions.use(language: nil) }

            ForEach(DebugOptions.languages, id: \.self) { code in
                choice(name(of: code), isOn: picked == code) { DebugOptions.use(language: code) }
            }
        }

        Divider()

        Button(resetName) { DebugOptions.resetSettings() }
    }

    /// A menu item with a checkmark when it is the current choice. SwiftUI makes those from a
    /// "toggle", an on/off switch.
    private func choice(
        _ name: String, isOn: Bool, pick: @escaping () -> Void
    ) -> some View {
        // A toggle needs to know two things: is it on, and what to do when it is clicked. Clicking
        // the current choice does nothing.
        Toggle(name, isOn: Binding(get: { isOn }, set: { _ in if !isOn { pick() } }))
    }

    /// A language's name in that language, such as "română" for "ro".
    private func name(of code: String) -> String {
        Locale(identifier: code).localizedString(forIdentifier: code) ?? code
    }
}
#endif
