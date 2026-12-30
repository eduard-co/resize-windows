// Keeps the lines of the live log: what the app sees and does, and how long it takes. The window
// that shows them is in DebugLogWindow.swift. Both are only in the Debug build, the version for
// developers.
//
// Every line also goes to the log of macOS itself. If the app gets stuck and has to be forced to
// quit, you can still read it there: open the Console app and search for "resize-windows".

#if DEBUG
import AppKit
import Combine
import OSLog

/// The list of lines, and some numbers about the scans. A "scan" is one look at which windows are
/// open.
final class DebugLog: ObservableObject {
    /// The one that everybody uses.
    static let shared = DebugLog()

    /// One line in the log.
    struct Line: Identifiable {
        let id: Int
        let time: Date
        let text: String
    }

    /// The lines, oldest first.
    @Published private(set) var lines: [Line] = []

    /// How long the scans took: the last one, the slowest, and all of them added up.
    @Published private(set) var lastScan: Duration?
    private(set) var slowestScan = Duration.zero
    private(set) var totalScanTime = Duration.zero
    private(set) var scanCount = 0

    /// Should every scan get a line of its own? There is about one per second, so normally not.
    @Published var showsEveryScan = false

    /// The windows the last scan found, by their id.
    private var windows: [WindowInfo.ID: WindowInfo] = [:]

    /// The oldest lines are thrown away once there are more than this.
    private static let maximumLines = 2000

    /// A scan that takes longer than this always gets a line.
    private static let slowScan = Duration.milliseconds(250)

    /// The way to the log of macOS. "nonisolated" means that every part of the app may use it, also
    /// when the part that draws the screen is stuck.
    private nonisolated static let system = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "resize-windows", category: "debug")

    // MARK: - Adding lines

    /// Adds a line. The titles of windows can be private, so they never go in here.
    func add(_ text: String) {
        Self.system.notice("\(text, privacy: .public)")

        // Number the lines, so that each one has its own id.
        lines.append(Line(id: (lines.last?.id ?? 0) + 1, time: Date(), text: text))
        if lines.count > Self.maximumLines { lines.removeFirst(lines.count - Self.maximumLines) }
    }

    /// Removes all the lines, and starts counting again.
    func clear() {
        lines = []
        lastScan = nil
        slowestScan = .zero
        totalScanTime = .zero
        scanCount = 0
    }

    /// Notes a scan: how long it took, and what is different from the one before.
    func scanned(_ found: [WindowInfo], took time: Duration) {
        let isFirst = scanCount == 0 && windows.isEmpty
        scanCount += 1
        totalScanTime += time
        slowestScan = max(slowestScan, time)
        lastScan = time

        if showsEveryScan || isFirst || time > Self.slowScan {
            add("Scan: \(found.count) windows in \(time.text)")
        }

        let old = windows
        windows = Dictionary(uniqueKeysWithValues: found.map { ($0.id, $0) })

        // The first time, every window is new. One line with the number is enough then.
        guard !isFirst else { return }

        for window in found {
            if let before = old[window.id] {
                if let change = Self.change(from: before, to: window) {
                    add("\(window.appName): \(change)")
                }
            } else {
                add("\(window.appName): new window, \(window.frame.text)")
            }
        }

        // Closed, or on another desktop: the scan can't tell.
        for window in old.values where windows[window.id] == nil {
            add("\(window.appName): a window is no longer listed")
        }
    }

    /// Says what changed about a window, or nil ("nothing") if it is the same.
    private static func change(from old: WindowInfo, to new: WindowInfo) -> String? {
        if old.isMinimized != new.isMinimized {
            return new.isMinimized ? "went into the Dock" : "came out of the Dock"
        }

        if old.isFullScreen != new.isFullScreen {
            return new.isFullScreen ? "went full screen" : "left full screen"
        }

        if old.size != new.size { return "now \(new.frame.text), was \(old.size.text)" }
        if old.frame.origin != new.frame.origin { return "moved, now \(new.frame.text)" }
        return nil
    }

    /// Notes a resize. This is the line that shows whether an app does as it is told.
    func resized(_ id: WindowInfo.ID, asked: CGSize, got: CGSize, took time: Duration) {
        add("\(name(id)): asked for \(asked.text), got \(got.text) (\(time.text))")
    }

    /// Notes a move, which happens when windows go back to their places.
    func moved(_ id: WindowInfo.ID, asked: CGRect, got: CGRect) {
        add("\(name(id)): asked to move to \(asked.text), got \(got.text)")
    }

    /// Notes something that didn't work.
    func failed(_ id: WindowInfo.ID, _ action: String, _ error: Error) {
        add("\(name(id)): \(action), but it failed: \(error.localizedDescription)")
    }

    /// The name of the app a window belongs to.
    private func name(_ id: WindowInfo.ID) -> String { windows[id]?.appName ?? "Unknown window" }

    // MARK: - Watching the app itself

    /// Starts writing down things about the app. Runs once, when the app opens.
    func start() {
        let version = Bundle.main.preferredLocalizations.first ?? "?"
        add("Opened. Language: \(version). Permission: \(AccessibilityPermission.isGranted)")

        // Ask macOS to tell us about these two moments. "queue: .main" means: tell the part of the
        // app that draws the screen. "assumeIsolated" tells Swift that we are really there.
        let center = NotificationCenter.default
        center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                let sizes = NSScreen.screens.map(\.frame.size.text).joined(separator: ", ")
                DebugLog.shared.add("Displays changed: \(sizes)")
            }
        }

        center.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { DebugLog.shared.add("Quitting") }
        }

        // "detached" runs this apart from everything else, so that it carries on when the rest of
        // the app is stuck.
        Task.detached { await Self.watchForStuckApp() }
    }

    /// Asks the main part of the app "are you still there?" every second. That is the part that
    /// draws the screen and handles clicks, so if it doesn't answer, the app is frozen.
    ///
    /// It also asks what that part is busy with, its "mode". In every mode but the default one,
    /// clicks and commands such as Quit can be left waiting. An open menu does that too, so a line
    /// about it doesn't have to mean trouble.
    private nonisolated static func watchForStuckApp() async {
        // This clock stands still while the Mac sleeps.
        let clock = SuspendingClock()
        var busyMode: String?
        var busyCount = 0

        while !Task.isCancelled {
            let start = clock.now

            // If there is no answer within two seconds, say so in the log of macOS right away. The
            // window with the live log can't show it, because it is frozen as well.
            let alarm = Task.detached {
                try await Task.sleep(for: .seconds(2), clock: clock)
                system.error("The app has not answered for 2 seconds")
            }

            let mode = await MainActor.run { RunLoop.main.currentMode?.rawValue }
            alarm.cancel()

            let waited = clock.now - start
            if waited > .milliseconds(500) {
                await shared.add("The app was stuck for \(waited.text)")
            }

            if let mode, mode != RunLoop.Mode.default.rawValue {
                // Count how many times in a row we see it, and only mention it at the third.
                busyCount += 1
                busyMode = mode
                if busyCount == 3 { await shared.add("Busy for 3 seconds, mode: \(mode)") }
            } else {
                if busyCount >= 3, let busyMode {
                    await shared.add("No longer busy, mode was: \(busyMode)")
                }

                busyCount = 0
            }

            try? await Task.sleep(for: .seconds(1))
        }
    }
}
#endif
