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
        }
        // The window can only get the sizes that ContentView allows: any height, but one width.
        .windowResizability(.contentSize)
        .defaultSize(width: 940, height: 660)
        .windowToolbarStyle(.unified(showsTitle: false))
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
        let changes: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification,
            NSWindow.willCloseNotification,
            NSApplication.didHideNotification,
            NSApplication.didUnhideNotification,
            NSMenu.didAddItemNotification,
            NSMenu.didRemoveItemNotification,
        ]
        for name in changes {
            NotificationCenter.default.addObserver(
                self, selector: #selector(updateApp), name: name, object: nil)
        }
        updateApp()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Waits for the current event to finish, because a closing window still counts as visible.
    @objc private func updateApp() {
        DispatchQueue.main.async {
            // macOS always adds a View menu, but this app has nothing to put in it.
            let menus = NSApp.mainMenu?.items ?? []
            menus.first { $0.submenu?.items.isEmpty == true }?.isHidden = true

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
