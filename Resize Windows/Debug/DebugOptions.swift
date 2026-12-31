// Pretends that things are different from how they really are, so that developers can try out rare
// situations: a monitor that is unplugged, or a Mac that hasn't given its permission yet. The
// switches for it are in the Debug menu, in DebugMenu.swift.
//
// Everything in the Debug folder is only in the Debug build, the version for developers.
// "#if DEBUG" leaves the rest of the file out of the version that people download.

#if DEBUG
import AppKit
import Combine
import ServiceManagement
import Synchronization

/// What we are pretending right now, and the actions of the Debug menu.
///
/// "ObservableObject" and "@Published" mean that the menu redraws when one of these changes.
final class DebugOptions: ObservableObject {
    /// The one that everybody uses.
    static let shared = DebugOptions()

    // MARK: - Pretend displays

    /// What we pretend about the displays. An "enum" is a fixed list of choices.
    nonisolated enum Pretence: Equatable {
        /// Nothing: use the displays that are really there.
        case nothing

        /// The display with this id was unplugged.
        case unplugged(String)

        /// One more monitor is connected.
        case extraMonitor
    }

    /// A display that is really there, for the menu.
    struct RealDisplay: Identifiable, Equatable {
        let id: String
        let name: String
    }

    /// The choice that is made now.
    @Published private(set) var pretence = Pretence.nothing

    /// The displays that are really connected.
    @Published private(set) var realDisplays: [RealDisplay] = []

    /// Changes the list of real displays into the list that the app gets to see.
    func pretend(_ displays: [Display]) -> [Display] {
        // Note the real ones for the menu. "zip" walks through two lists side by side.
        let real = zip(NSScreen.screens, displays).map { screen, display in
            RealDisplay(id: display.id, name: screen.localizedName)
        }

        if realDisplays != real { realDisplays = real }
        return Self.apply(pretence, to: displays)
    }

    /// The same, but without looking at the real Mac, so that it can be tested.
    nonisolated static func apply(_ pretence: Pretence, to displays: [Display]) -> [Display] {
        switch pretence {
        case .nothing:
            return displays

        case .unplugged(let id):
            // Leave that one out. A Mac always has at least one display, so never leave out the
            // last one.
            let rest = displays.filter { $0.id != id }
            return rest.isEmpty ? displays : rest

        case .extraMonitor:
            // Put it to the right of all the others, where no real window can be.
            let right = displays.map(\.frame.maxX).max() ?? 0
            let frame = CGRect(x: right, y: 0, width: 1920, height: 1080)
            let monitor = Display(
                id: "pretend-monitor", name: "Pretend monitor", frame: frame,
                visibleFrame: CGRect(x: right, y: 25, width: 1920, height: 1055))
            return displays + [monitor]
        }
    }

    /// Starts or stops pretending. "Remember windows per display" then notices the change by
    /// itself, as it would with a real monitor.
    func change(to new: Pretence) {
        guard pretence != new else { return }
        pretence = new

        switch new {
        case .nothing: DebugLog.shared.add("Displays: back to the real ones")
        case .unplugged(let id):
            let name = realDisplays.first { $0.id == id }?.name ?? "a display"
            DebugLog.shared.add("Displays: pretending that \(name) is unplugged")
            Task { await Self.moveWindowsOffMissingDisplay() }
        case .extraMonitor: DebugLog.shared.add("Displays: pretending that a monitor is plugged in")
        }
    }

    /// When a real monitor is unplugged, macOS moves its windows to a display that is left. The
    /// pretend one is still there, so macOS does nothing, and we do it instead.
    private static func moveWindowsOffMissingDisplay() async {
        let manager = AccessibilityWindowManager()

        for window in await manager.listWindows() {
            // A window that touches none of the displays that are left was on the missing one.
            guard
                window.resizeBlocker == nil, !window.isMinimized, let display = window.display,
                !window.frame.intersects(display.frame)
            else { continue }

            let place = ScreenGeometry.frame(
                for: window.size, near: window.frame.origin, in: display.visibleFrame,
                centered: false)

            // "try?" means: if this goes wrong, carry on with the next window.
            _ = try? await manager.move(window.id, to: place)
        }
    }

    // MARK: - Pretending that there is no permission

    /// Should the app act as if it may not see other windows? The switch in the menu changes this.
    @Published var showsPermissionScreen = false {
        didSet {
            let hides = showsPermissionScreen
            Self.hidesPermission.withLock { $0 = hides }
            DebugLog.shared.add(
                hides ? "Permission: pretending it is missing" : "Permission: the real one")
        }
    }

    /// The same answer, for the code that checks the permission. That code can run in any part of
    /// the app. A "Mutex" is a lock that lets only one of them look at a time.
    nonisolated static let hidesPermission = Mutex(false)

    // MARK: - Language and settings

    /// The app's name inside macOS. Its settings are saved under this name.
    private static var bundleID: String { Bundle.main.bundleIdentifier ?? "" }

    /// The setting in which macOS looks for the language of one app.
    private static let languageKey = "AppleLanguages"

    /// The languages the app is translated into, by their short codes. "Base" isn't a language.
    static var languages: [String] {
        Bundle.main.localizations.filter { $0 != "Base" }.sorted()
    }

    /// The language that was picked in the Debug menu, or nil to follow the Mac.
    static var pickedLanguage: String? {
        // Look only at this app's own settings. Otherwise we would find the language of the Mac.
        let settings = UserDefaults.standard.persistentDomain(forName: bundleID)
        return (settings?[languageKey] as? [String])?.first
    }

    /// Uses another language, or the Mac's own if it is nil. An app reads its language only when it
    /// starts, so it has to start again.
    static func use(language: String?) {
        if let language {
            UserDefaults.standard.set([language], forKey: languageKey)
        } else {
            UserDefaults.standard.removeObject(forKey: languageKey)
        }

        relaunch()
    }

    /// Forgets all settings of the Debug build, and starts it again as if it were new. The other
    /// copy of the app has its own settings, so nothing happens to those.
    static func resetSettings() {
        // macOS keeps "Open at login" itself, so take the app off that list separately.
        if LoginItem.isOn { try? LoginItem.turn(on: false) }

        UserDefaults.standard.removePersistentDomain(forName: bundleID)
        relaunch()
    }

    /// Opens a second copy of the app, and then quits this one. If Xcode started the app, Xcode
    /// only sees it stop: it doesn't follow the new one.
    static func relaunch() {
        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = true

        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options) {
            _, error in

            // This part runs once the new copy is open, or once that has failed. macOS runs it in
            // another part of the app, so "Task" sends it back to the main one.
            let problem = error?.localizedDescription
            Task { @MainActor in
                if let problem {
                    DebugLog.shared.add("Couldn't start again: \(problem)")
                } else {
                    NSApp.terminate(nil)
                }
            }
        }
    }
}
#endif
