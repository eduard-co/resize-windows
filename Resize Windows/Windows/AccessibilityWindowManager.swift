import AppKit
import ApplicationServices

/// Finds and resizes other apps' windows through the macOS Accessibility API.
///
/// Accessibility calls are synchronous messages to the other app, so they run on this actor
/// instead of the main thread, with a timeout for apps that don't answer.
actor AccessibilityWindowManager: WindowManaging {
    private nonisolated struct RunningApp: Sendable {
        let processID: pid_t
        let name: String
    }

    private static let messagingTimeout: Float = 0.5
    /// Has no public constant in the Accessibility headers.
    private static let fullScreenAttribute = "AXFullScreen"

    private struct TrackedWindow {
        let element: AXUIElement
        /// Counts up with each window discovered.
        let number: Int
        let info: WindowInfo
    }

    private var tracked: [WindowInfo.ID: TrackedWindow] = [:]
    private var lastNumber = 0

    func listWindows() async -> [WindowInfo] {
        let apps = await Self.runningApps()
        let displays = await Self.displays()

        var found: [WindowInfo.ID: TrackedWindow] = [:]
        var windows: [WindowInfo] = []
        for app in apps {
            let appElement = AXUIElementCreateApplication(app.processID)
            AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)

            var appWindows: [TrackedWindow] = []
            guard let elements = appElement.windows else {
                // Keep a busy app's windows in the list instead of dropping them for a moment.
                let previous = tracked.filter { $0.value.info.processID == app.processID }
                found.merge(previous) { _, new in new }
                windows += previous.values.sorted { $0.number < $1.number }.map(\.info)
                continue
            }

            for element in elements {
                AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
                guard
                    element.string(kAXRoleAttribute) == kAXWindowRole,
                    let frame = element.frame
                else { continue }

                let title = element.string(kAXTitleAttribute) ?? ""
                // Skips the untitled helper windows some apps keep around.
                guard
                    !title.isEmpty
                        || element.string(kAXSubroleAttribute) == kAXStandardWindowSubrole
                else { continue }

                let known = tracked.first { CFEqual($0.value.element, element) }
                if known == nil { lastNumber += 1 }
                let info = WindowInfo(
                    id: known?.key ?? UUID(),
                    processID: app.processID,
                    appName: app.name,
                    title: title,
                    frame: frame,
                    display: ScreenGeometry.display(for: frame, in: displays),
                    isMinimized: element.bool(kAXMinimizedAttribute),
                    isFullScreen: element.bool(Self.fullScreenAttribute),
                    isResizable: element.isSettable(kAXSizeAttribute)
                )
                let window = TrackedWindow(
                    element: element, number: known?.value.number ?? lastNumber, info: info)
                found[info.id] = window
                appWindows.append(window)
            }
            // Apps report their windows front to back. Sorting by discovery instead keeps the
            // list from reshuffling whenever the user switches windows.
            windows += appWindows.sorted { $0.number < $1.number }.map(\.info)
        }
        tracked = found
        return windows
    }

    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize {
        guard let window = tracked[id]?.element, let current = window.frame else {
            throw WindowError.windowClosed
        }
        guard !window.bool(Self.fullScreenAttribute) else { throw WindowError.fullScreen }
        guard window.isSettable(kAXSizeAttribute) else { throw WindowError.notResizable }

        if window.bool(kAXMinimizedAttribute) {
            _ = window.setMinimized(false)
        }

        let display = ScreenGeometry.display(for: current, in: await Self.displays())
        func origin(for size: CGSize) -> CGPoint? {
            guard let display else { return nil }
            return ScreenGeometry.frame(
                for: size, near: current.origin, in: display.visibleFrame, centered: centered
            ).origin
        }

        // Move the window to where the new size belongs before resizing it: many apps clamp a
        // resize to the space right of and below the window. The second attempt is for apps that
        // were still moving when the first resize arrived.
        var final = current
        for _ in 0..<2 {
            if let origin = origin(for: size) { _ = window.setPosition(origin) }
            let result = window.setSize(size)
            guard result == .success else { throw WindowError.refused(code: result.rawValue) }
            final = try await settledFrame(of: window, target: size)
            if Resolution(final.size) == Resolution(size) { break }
        }

        // The app may have picked another size or moved, so place the window again.
        if let origin = origin(for: final.size), origin != final.origin {
            _ = window.setPosition(origin)
        }
        return final.size
    }

    /// Some apps resize asynchronously or animate, so give them a moment to reach the target.
    private func settledFrame(of window: AXUIElement, target: CGSize) async throws -> CGRect {
        for _ in 0..<10 {
            if let frame = window.frame, Resolution(frame.size) == Resolution(target) {
                return frame
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        guard let frame = window.frame else { throw WindowError.windowClosed }
        return frame
    }

    /// Apps that appear in the Dock. This app is left out: it has no reason to resize itself,
    /// and its own Accessibility calls would have to run on the main thread.
    @MainActor
    private static func runningApps() -> [RunningApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0 != .current && !$0.isTerminated }
            .map {
                RunningApp(
                    processID: $0.processIdentifier,
                    name: $0.localizedName ?? String(localized: "Unknown app"))
            }
            .sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame
                    ? $0.processID < $1.processID : order == .orderedAscending
            }
    }

    @MainActor
    private static func displays() -> [Display] {
        // The first screen is always the primary one, which defines the coordinate origin.
        guard let primary = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map {
            Display(
                frame: ScreenGeometry.flipped($0.frame, primaryDisplayHeight: primary.frame.height),
                visibleFrame: ScreenGeometry.flipped(
                    $0.visibleFrame, primaryDisplayHeight: primary.frame.height))
        }
    }
}
