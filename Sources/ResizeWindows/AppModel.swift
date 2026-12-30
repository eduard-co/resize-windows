import Foundation
import ResizeWindowsCore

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

    private let windowManager: any WindowManaging

    init(windowManager: any WindowManaging = AccessibilityWindowManager()) {
        self.windowManager = windowManager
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

    func refresh() async {
        hasPermission = AccessibilityPermission.isGranted
        guard hasPermission else { return }
        windows = await windowManager.listWindows()
        hasScanned = true
        if selectedWindow == nil { selection = nil }
    }

    func resizeSelectedWindow(to resolution: Resolution) async {
        guard let window = selectedWindow, !isResizing else { return }
        isResizing = true
        defer { isResizing = false }

        let outcome: Status
        do {
            let actual = Resolution(try await windowManager.resize(window.id, to: resolution.size))
            outcome = actual == resolution
                ? .success("Resized to \(actual.label).")
                : .warning("Asked for \(resolution.label), but the window settled at \(actual.label).")
        } catch {
            outcome = .failure(error.localizedDescription)
        }

        await refresh()
        // Don't show the result under a window the user picked in the meantime.
        if selection == window.id || selection == nil { status = outcome }
    }
}
