// START HERE. This is where the app begins when someone opens it.
//
// The file has three parts:
//   1. MyApp describes what the app is made of: one window and one menu bar icon.
//   2. AppDelegate reacts to things macOS tells the app, such as "you have finished starting".
//   3. A small helper at the end finds the app's own window.
//
// A good reading order after this file: AppModel.swift (what the app remembers and does), then
// ContentView.swift (what the window shows).

// "import" borrows ready-made code, so we don't have to write it ourselves.
// AppKit is Apple's older toolbox for Mac apps, and SwiftUI is the newer one for drawing screens.
import AppKit
import SwiftUI

/// The app itself. "@main" tells the computer: start running here.
/// A "struct" is a small bundle of values and actions that belong together.
@main
struct MyApp: App {
    /// Connects the AppDelegate further down, so that macOS can tell it what is going on.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    /// The app's memory: the list of windows, which one is picked, and so on.
    /// "@StateObject" creates it once and keeps it for as long as the app runs.
    @StateObject private var model = AppModel()

    /// The parts of the app that people can see. SwiftUI reads this and puts them on the screen.
    var body: some Scene {
        // Part one: the main window, with its title and a name the code can find it by.
        Window("Resize Windows", id: Self.mainWindowID) {
            ContentView()

                // Hands the app's memory to everything inside the window.
                .environmentObject(model)
        }

        // The window can only get the sizes that ContentView allows: any height, but one width.
        .windowResizability(.contentSize)

        // How big the window is the very first time it opens.
        .defaultSize(width: 940, height: 660)

        // Puts the buttons at the top in one bar with the red, yellow and green ones. The window's
        // name isn't shown there.
        .windowToolbarStyle(.unified(showsTitle: false))

        // The menus at the top of the screen, next to the Apple logo.
        .commands { AppCommands(model: model) }

        // Part two: the small icon at the top right of the screen, near the clock.
        // "macwindow" is the name of a picture that comes with macOS.
        MenuBarExtra("Resize Windows", systemImage: "macwindow") {
            MenuBarMenu()
        }
    }

    /// The main window's name inside the code. People never see it.
    /// It is written down once, so that every place that needs it uses exactly the same word.
    static let mainWindowID = "main"
}

/// Keeps the app running in the menu bar, with a Dock icon only while its window is visible.
///
/// macOS calls the functions below by itself at the right moments. That is why nothing else in
/// this app seems to use them, and why their names are so long: Apple chose them.
///
/// A "class" is like a struct, except that everyone who uses it shares the same one.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Runs just before the app has finished starting.
    /// Removes the menu items macOS adds by itself that make no sense here.
    func applicationWillFinishLaunching(_ notification: Notification) {
        // No tabs: this app only ever has one window.
        NSWindow.allowsAutomaticWindowTabbing = false

        // UserDefaults is where an app keeps its settings. These two switch off the Dictation and
        // Emoji menu items, because there is hardly anything to type in this app.
        UserDefaults.standard.register(defaults: [
            "NSDisabledDictationMenuItem": true,
            "NSDisabledCharacterPaletteMenuItem": true,
        ])
    }

    /// Runs once, when the app has finished starting.
    func applicationDidFinishLaunching(_ notification: Notification) {
        // A "notification" here is a message inside the app, not a pop-up on the screen.
        // This list names every message that could mean our window appeared or disappeared, or
        // that the menus at the top of the screen changed.
        let changes: [Notification.Name] = [
            // The window was picked, so typing now goes to it.
            NSWindow.didBecomeKeyNotification,

            // The window was covered up by other windows, or uncovered again.
            NSWindow.didChangeOcclusionStateNotification,

            // The window was shrunk into the Dock (the yellow button).
            NSWindow.didMiniaturizeNotification,

            // The window came back out of the Dock.
            NSWindow.didDeminiaturizeNotification,

            // The window is about to close (the red button).
            NSWindow.willCloseNotification,

            // The whole app was hidden, or shown again.
            NSApplication.didHideNotification,
            NSApplication.didUnhideNotification,

            // Something was added to a menu, or taken out of one.
            NSMenu.didAddItemNotification,
            NSMenu.didRemoveItemNotification,
        ]

        // Ask for each message in turn: "when this happens, run updateApp".
        for name in changes {
            NotificationCenter.default.addObserver(
                self, selector: #selector(updateApp), name: name, object: nil)
        }

        // Run it once right away too, so that everything is correct from the start.
        updateApp()

        // Bring the app in front of the other apps.
        NSApp.activate(ignoringOtherApps: true)
    }

    /// macOS asks: "The last window was closed. Should the app quit?"
    /// The answer is no (false), because the app lives on in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Hides the empty View menu, and shows or hides the Dock icon, depending on whether our
    /// window is open.
    ///
    /// "@objc" lets older parts of macOS call this function.
    @objc private func updateApp() {
        // "async" means: do this in a moment, once the current job is done. We have to wait,
        // because a window that is just closing still counts as visible.
        DispatchQueue.main.async {
            // macOS always adds a View menu, but this app has nothing to put in it.
            // So look for the first menu with nothing in it, and hide it. "$0" is the menu being
            // looked at, and "?? []" means: if there are no menus yet, use an empty list.
            let menus = NSApp.mainMenu?.items ?? []
            menus.first { $0.submenu?.items.isEmpty == true }?.isHidden = true

            // Stays true while other windows cover it, so the icon doesn't come and go.
            // "?? false" means: if there is no window at all, use false.
            let isVisible = NSApp.contentWindow?.isVisible ?? false

            // "a ? b : c" is a short way to write: if a, then b, otherwise c.
            // "regular" is an app with a Dock icon, and "accessory" is one without.
            let policy: NSApplication.ActivationPolicy = isVisible ? .regular : .accessory

            // Only change it if it is different, so that nothing happens needlessly.
            if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
        }
    }
}

/// An "extension" adds something new to code that already exists. Here we teach Apple's
/// NSApplication, which stands for the running app, how to find our main window.
extension NSApplication {
    /// The app's own window, as opposed to its menu bar item and the About panel.
    ///
    /// The "?" after NSWindow means there may be nothing to find, for example once it is closed.
    var contentWindow: NSWindow? {
        // Go through all the app's windows and take the first one that has a title bar and isn't
        // a "panel", which is Apple's word for a small helper window. "$0" is the one being
        // looked at, and "!" means "not".
        windows.first { $0.styleMask.contains(.titled) && !($0 is NSPanel) }
    }
}
