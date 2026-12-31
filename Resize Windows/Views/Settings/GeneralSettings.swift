// The General tab of the settings: how the app opens, and whether macOS and Safari let it do its
// work.

import AppKit
import SwiftUI

/// Everything in the General tab.
struct GeneralSettings: View {
    /// The app's shared memory. It knows whether we may resize windows.
    @EnvironmentObject private var model: AppModel

    /// Should the main window appear when someone opens the app? "@AppStorage" saves it on the Mac.
    @AppStorage(StartWindow.key) private var showsWindow = true

    /// Is the button in Safari on? It is nil until we know.
    @State private var isSafariButtonOn: Bool?

    /// Three boxes below each other. The two "task" lines keep checking for as long as this tab is
    /// visible, because these things are changed in other apps, and they don't tell us.
    var body: some View {
        SettingsPage {
            SettingsBox {
                OpenAtLoginToggle().settingsRow()

                SettingsLine()

                Toggle(isOn: $showsWindow) {
                    SettingsLabel(
                        title: "Show the window when the app opens",
                        explanation: "At login, only the menu bar icon appears.")
                }
                .toggleStyle(.switch)
                .settingsRow()
            }

            SettingsBox { accessibility }

            SettingsBox { safari }
        }
        .task { await model.watchPermission() }
        .task {
            while !Task.isCancelled {
                isSafariButtonOn = await SafariButton.isOn()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Whether macOS lets us resize windows, with a button if it doesn't.
    private var accessibility: some View {
        HStack(spacing: 14) {
            SettingsLabel(
                title: "Accessibility access",
                explanation: "Needed to see and resize other apps' windows.")

            if model.hasPermission {
                SettingsStatus(text: "Allowed", color: .green)
            } else {
                SettingsStatus(text: "Not allowed", color: .orange)
                Button("Open System Settings") { PermissionView.openSettings() }.fixedSize()
            }
        }
        .settingsRow()
    }

    /// Whether the button in Safari is on, with a button to change that.
    private var safari: some View {
        HStack(spacing: 14) {
            SettingsLabel(
                title: "Button in Safari",
                explanation: isSafariButtonOn == true
                    ? "Gives web pages an exact size."
                    : "Gives web pages an exact size. Turn it on under Extensions.")

            // Say nothing if we don't know.
            if let isSafariButtonOn {
                SettingsStatus(
                    text: isSafariButtonOn ? "On" : "Off", color: isSafariButtonOn ? .green : .gray)
            }

            Button("Open Safari Settings") { Task { await SafariButton.openSettings() } }.fixedSize()
        }
        .settingsRow()
    }
}

/// Decides whether the main window appears when the app opens.
enum StartWindow {
    /// The name under which the setting is saved.
    static let key = "showsWindowAtStart"

    /// The answer. Without permission the window always appears, because it explains what to do. If
    /// nothing was saved yet, it appears too.
    static var isWanted: Bool {
        let isOn = UserDefaults.standard.object(forKey: key) as? Bool ?? true
        return isOn || !AccessibilityPermission.isGranted
    }
}
