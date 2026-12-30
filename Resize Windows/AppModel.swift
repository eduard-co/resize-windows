import AppKit
import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    enum Status: Equatable {
        case success(String)
        case warning(String)
        case failure(String)
    }

    @Published private(set) var hasPermission = AccessibilityPermission.isGranted
    @Published private(set) var windows: [WindowInfo] = []
    @Published private(set) var hasScanned = false
    @Published private(set) var isResizing = false
    @Published private(set) var status: Status?
    @Published var selection: WindowInfo.ID? {
        didSet { if selection != oldValue { status = nil } }
    }

    /// Applies to every window and is remembered between launches.
    @Published var centersWindows: Bool {
        didSet { UserDefaults.standard.set(centersWindows, forKey: Self.centersWindowsKey) }
    }

    private static let centersWindowsKey = "centersWindows"

    private let windowManager: any WindowManaging

    init(windowManager: any WindowManaging = AccessibilityWindowManager()) {
        self.windowManager = windowManager
        centersWindows = UserDefaults.standard.object(forKey: Self.centersWindowsKey) as? Bool ?? true
    }

    var selectedWindow: WindowInfo? { windows.first { $0.id == selection } }

    /// macOS sends no notification when the permission changes, so check until it is granted.
    func waitForPermission() async {
        while !Task.isCancelled {
            hasPermission = AccessibilityPermission.isGranted
            if hasPermission { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    /// Keeps the list up to date until cancelled. Pauses while nobody can see it.
    func watchWindows() async {
        while !Task.isCancelled {
            // Not `NSApp.occlusionState`, which also counts the menu bar icon.
            let isVisible = NSApp.contentWindow?.occlusionState.contains(.visible) ?? false
            if isVisible, !isResizing { await refresh() }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    /// Only publishes what changed, so that a scan that finds nothing new doesn't redraw the UI.
    private func refresh() async {
        let isGranted = AccessibilityPermission.isGranted
        if hasPermission != isGranted { hasPermission = isGranted }
        guard isGranted else { return }

        let found = await windowManager.listWindows()
        if windows != found { windows = found }
        if !hasScanned { hasScanned = true }
        if selection != nil, selectedWindow == nil { selection = nil }
    }

    func resizeSelectedWindow(to resolution: Resolution) async {
        guard let window = selectedWindow, !isResizing else { return }
        isResizing = true
        defer { isResizing = false }

        let outcome: Status
        do {
            let actual = Resolution(
                try await windowManager.resize(
                    window.id, to: resolution.size, centered: centersWindows))
            outcome = actual == resolution
                ? .success(String(localized: "Resized to \(actual.label)."))
                : .warning(
                    String(localized: """
                        Asked for \(resolution.label), but the window settled at \(actual.label).
                        """))
        } catch {
            outcome = .failure(error.localizedDescription)
        }

        await refresh()
        // Don't show the result under a window the user picked in the meantime.
        if selection == window.id || selection == nil { status = outcome }
    }
}
