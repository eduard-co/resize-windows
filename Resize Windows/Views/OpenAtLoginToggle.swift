// The switch "Open at login" in the settings. LoginItem.swift does the real work. This file shows the
// switch, and a message if macOS doesn't allow it.

import AppKit
import SwiftUI

/// The switch, and the message that can appear when it is clicked.
struct OpenAtLoginToggle: View {
    /// Whether the switch is on. This is a copy of what macOS said the last time we asked.
    @State private var isOn = LoginItem.isOn

    /// True while the message is on the screen.
    @State private var showsProblem = false

    /// What went wrong, in macOS's own words. It is empty if the person only has to allow it.
    @State private var problem = ""

    /// The switch. The lines under it keep it correct and show the message.
    var body: some View {
        // A switch needs to know two things: is it on, and what to do when it is clicked.
        Toggle(isOn: Binding(get: { isOn }, set: { turn(on: $0) })) {
            SettingsLabel(title: "Open at login")
        }
        .toggleStyle(.switch)

        // Ask macOS again when the switch appears, and when the person comes back to the app.
        // They may have changed it in System Settings.
        .onAppear { isOn = LoginItem.isOn }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            isOn = LoginItem.isOn
        }
        .alert("Resize Windows can't open at login yet", isPresented: $showsProblem) {
            Button("Open System Settings") { LoginItem.openSettings() }
            Button("Cancel", role: .cancel) {}
        } message: {
            if problem.isEmpty {
                Text("Turn on Resize Windows in System Settings, under Login Items.")
            } else {
                Text(verbatim: problem)
            }
        }
    }

    /// Asks macOS to change the setting, and then shows what macOS made of it.
    private func turn(on: Bool) {
        problem = ""

        // "do" tries something that can go wrong. If it does, we jump to "catch".
        do {
            try LoginItem.turn(on: on)
        } catch {
            problem = error.localizedDescription
        }

        // Don't assume that it worked: ask. That way the switch never says something untrue.
        isOn = LoginItem.isOn
        guard isOn != on else { return }

        // If the person only has to allow it, our own explanation is clearer than macOS's.
        if LoginItem.needsApproval { problem = "" }
        showsProblem = true
    }
}
