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

    private var elements: [WindowInfo.ID: AXUIElement] = [:]

    func listWindows() async -> [WindowInfo] {
        let apps = await Self.runningApps()
        let displays = await Self.displays()

        var found: [WindowInfo.ID: AXUIElement] = [:]
        var windows: [WindowInfo] = []
        for app in apps {
            let appElement = AXUIElementCreateApplication(app.processID)
            AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)

            for element in appElement.windows {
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

                let id = elements.first { CFEqual($0.value, element) }?.key ?? UUID()
                found[id] = element
                windows.append(
                    WindowInfo(
                        id: id,
                        processID: app.processID,
                        appName: app.name,
                        title: title,
                        size: frame.size,
                        availableSize: ScreenGeometry.display(for: frame, in: displays)?.size,
                        isMinimized: element.bool(kAXMinimizedAttribute),
                        isFullScreen: element.bool(Self.fullScreenAttribute),
                        isResizable: element.isSettable(kAXSizeAttribute)
                    ))
            }
        }
        elements = found
        return windows
    }

    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize {
        guard let window = elements[id], let current = window.frame else {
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
            return centered
                ? ScreenGeometry.centeredOrigin(for: size, in: display)
                : ScreenGeometry.origin(for: size, near: current.origin, in: display)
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
            .map { RunningApp(processID: $0.processIdentifier, name: $0.localizedName ?? "Unknown app") }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    @MainActor
    private static func displays() -> [CGRect] {
        // The first screen is always the primary one, which defines the coordinate origin.
        guard let primary = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map {
            ScreenGeometry.flipped($0.visibleFrame, primaryDisplayHeight: primary.frame.height)
        }
    }
}
