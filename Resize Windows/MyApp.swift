import AppKit
import SwiftUI

@main
struct MyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Resize Windows", id: Self.mainWindowID) {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 680, minHeight: 440)
        }
        .defaultSize(width: 820, height: 560)
        .commands { AppCommands(model: model) }

        MenuBarExtra("Resize Windows", systemImage: "macwindow") {
            MenuBarMenu()
        }
    }

    static let mainWindowID = "main"
}

/// Keeps the app running in the menu bar, with a Dock icon only while its window is visible.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Removes the menu items macOS adds by itself that make no sense here.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        UserDefaults.standard.register(defaults: [
            "NSDisabledDictationMenuItem": true,
            "NSDisabledCharacterPaletteMenuItem": true,
        ])
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let windowChanges: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification,
            NSWindow.willCloseNotification,
            NSApplication.didHideNotification,
            NSApplication.didUnhideNotification,
        ]
        for name in windowChanges {
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowsChanged), name: name, object: nil)
        }
        windowsChanged()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Waits for the current event to finish, because a closing window still counts as visible.
    @objc private func windowsChanged() {
        DispatchQueue.main.async {
            // Stays true while other windows cover it, so the icon doesn't come and go.
            let isVisible = NSApp.contentWindow?.isVisible ?? false
            let policy: NSApplication.ActivationPolicy = isVisible ? .regular : .accessory
            if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
        }
    }
}

extension NSApplication {
    /// The app's own window, as opposed to its menu bar item and the About panel.
    var contentWindow: NSWindow? {
        windows.first { $0.styleMask.contains(.titled) && !($0 is NSPanel) }
    }
}
