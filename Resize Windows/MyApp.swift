// START HERE. This is where the app begins when someone opens it.
//
// The file has four parts:
//   1. MyApp describes the app's window and the menus at the top of the screen.
//   2. MainWindowContent is what goes inside that window.
//   3. AppDelegate reacts to things macOS tells the app, such as "you have finished starting". It
//      also creates the icon in the menu bar.
//   4. A small helper at the end finds the app's own window.
//
// A good reading order after this file: AppModel.swift (what the app remembers and does), then
// ContentView.swift (what the window shows). MenuBarController.swift runs the menu bar icon.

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

    /// The parts of the app that people can see. SwiftUI reads this and puts them on the screen.
    var body: some Scene {
        // The main window, with its title and a name the code can find it by.
        Window("Resize Windows", id: Self.mainWindowID) {
            MainWindowContent(appDelegate: appDelegate)

                // Hands the app's memory to everything inside the window.
                .environmentObject(appDelegate.model)
        }

        // The window can only get the sizes that ContentView allows. Dragging the window's own edges
        // changes its height, but not its width. Only the line beside the list changes that.
        .windowResizability(.contentSize)

        // How big the window is the very first time it opens.
        .defaultSize(width: 940, height: 660)

        // Puts the buttons at the top in one bar with the red, yellow and green ones. The window's
        // name isn't shown there.
        .windowToolbarStyle(.unified(showsTitle: false))

        // The menus at the top of the screen, next to the Apple logo.
        .commands { AppCommands(model: appDelegate.model) }
    }

    /// The main window's name inside the code. People never see it.
    /// It is written down once, so that every place that needs it uses exactly the same word.
    static let mainWindowID = "main"
}

/// What goes inside the main window. It also shows the rest of the app how to open this window
/// again, because only something inside a SwiftUI window can ask SwiftUI for that.
private struct MainWindowContent: View {
    /// The AppDelegate further down, which remembers how to open the window.
    let appDelegate: AppDelegate

    /// A tool that SwiftUI lends us for opening one of the app's windows.
    @Environment(\.openWindow) private var openWindow

    /// The real contents are in ContentView.swift. "onAppear" runs when they come on the screen.
    var body: some View {
        ContentView()
            .onAppear { appDelegate.reopenWindow = { openWindow(id: MyApp.mainWindowID) } }
    }
}

/// Keeps the app running in the menu bar, with a Dock icon only while its window is visible.
///
/// macOS calls the functions below by itself at the right moments. That is why nothing else in
/// this app seems to use them, and why their names are so long: Apple chose them.
///
/// A "class" is like a struct, except that everyone who uses it shares the same one.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The app's memory: the list of windows, which one is picked, and so on.
    /// The main window and the menu bar pop-up both use this one.
    #if DEBUG
    // Only in the Debug build, the version for developers: also write down what happens. Lines
    // between "#if DEBUG" and "#endif" are left out of the version that people download.
    let model = AppModel(windowManager: DebugWindowManager(real: AccessibilityWindowManager()))
    #else
    let model = AppModel()
    #endif

    /// The code that opens the main window again. The "?" means that it can be missing, which it
    /// is until that window has been on the screen once.
    var reopenWindow: (() -> Void)?

    /// The menu bar icon with its pop-up. It is kept here because it disappears when nobody keeps
    /// it.
    private var menuBar: MenuBarController?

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

        // Put the icon in the menu bar, and tell it what "Open Resize Windows" has to do.
        // "[weak self]" means: use this AppDelegate if it still exists, but don't keep it alive.
        menuBar = MenuBarController(model: model) { [weak self] in self?.openMainWindow() }

        // If the person wants it, start remembering where windows are for each set of displays.
        model.updateLayoutKeeper()

        if LoginItem.isLogin(NSAppleEventManager.shared().currentAppleEvent) {
            // The person just logged in and didn't ask for our window. macOS 27 doesn't open it
            // then. In case another version does, close it, so only the menu bar icon stays.
            NSApp.contentWindow?.close()
        } else {
            // The person opened the app, so bring it in front of the other apps.
            NSApp.activate(ignoringOtherApps: true)
        }

        #if DEBUG
        DebugLog.shared.start()
        #endif
    }

    /// Shows the main window and brings it to the front.
    private func openMainWindow() {
        // Without a Dock icon the app can't fully come to the front, so bring that back first.
        NSApp.setActivationPolicy(.regular)

        // If the whole app was hidden, show it again. "nil" means "nothing": macOS allows us to
        // say who is asking, and we have nothing to say there.
        NSApp.unhide(nil)

        // Open the main window, or go to it if it is already open.
        if let reopenWindow {
            reopenWindow()
        } else {
            // Does the same as opening the app again in Finder, which shows its window.
            NSWorkspace.shared.open(Bundle.main.bundleURL)
        }

        // If the window was shrunk into the Dock, bring it back out.
        NSApp.contentWindow?.deminiaturize(nil)

        // Finally, put the app in front of all the others.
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
