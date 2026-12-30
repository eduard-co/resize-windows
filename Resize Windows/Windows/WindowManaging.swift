import CoreGraphics
import Foundation

/// A snapshot of a window belonging to another app.
nonisolated struct WindowInfo: Identifiable, Hashable, Sendable {
    /// Stays the same between scans for as long as the window exists.
    let id: UUID
    let processID: pid_t
    let appName: String
    let title: String
    let size: CGSize
    /// The space available on the window's display, without the menu bar and Dock.
    let availableSize: CGSize?
    let isMinimized: Bool
    let isFullScreen: Bool
    let isResizable: Bool

    func isLargerThanScreen(_ resolution: Resolution) -> Bool {
        availableSize.map { !resolution.fits(in: $0) } ?? false
    }

    /// Why the window can't be resized, if it can't.
    var resizeBlocker: WindowError? {
        if isFullScreen { return .fullScreen }
        if !isResizable { return .notResizable }
        return nil
    }

    var displayTitle: String { title.isEmpty ? "Untitled window" : title }
}

nonisolated enum WindowError: LocalizedError, Equatable {
    case windowClosed
    case fullScreen
    case notResizable
    case refused(code: Int32)

    var errorDescription: String? {
        switch self {
        case .windowClosed:
            return "That window is no longer open."
        case .fullScreen:
            return "That window is in full screen. Leave full screen first, then try again."
        case .notResizable:
            return "The app doesn't allow that window to be resized."
        case .refused(let code):
            return "The app refused to resize the window (error \(code))."
        }
    }
}

nonisolated protocol WindowManaging: Sendable {
    func listWindows() async -> [WindowInfo]

    /// Resizes a window and returns the size it ended up with, which can differ from the
    /// requested one because apps enforce their own minimum, maximum and step sizes.
    /// With `centered`, the window also ends up in the middle of its display.
    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize
}
