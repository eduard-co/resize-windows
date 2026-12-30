import CoreGraphics
import Foundation

/// A snapshot of a window belonging to another app.
public struct WindowInfo: Identifiable, Hashable, Sendable {
    /// Stays the same between scans for as long as the window exists.
    public let id: UUID
    public let processID: pid_t
    public let appName: String
    public let title: String
    public let size: CGSize
    /// The space available on the window's display, without the menu bar and Dock.
    public let availableSize: CGSize?
    public let isMinimized: Bool
    public let isFullScreen: Bool
    public let isResizable: Bool

    public init(
        id: UUID,
        processID: pid_t,
        appName: String,
        title: String,
        size: CGSize,
        availableSize: CGSize?,
        isMinimized: Bool,
        isFullScreen: Bool,
        isResizable: Bool
    ) {
        self.id = id
        self.processID = processID
        self.appName = appName
        self.title = title
        self.size = size
        self.availableSize = availableSize
        self.isMinimized = isMinimized
        self.isFullScreen = isFullScreen
        self.isResizable = isResizable
    }

    public var displayTitle: String { title.isEmpty ? "Untitled window" : title }
}

public enum WindowError: LocalizedError, Equatable {
    case windowClosed
    case fullScreen
    case notResizable
    case refused(code: Int32)

    public var errorDescription: String? {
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

public protocol WindowManaging: Sendable {
    func listWindows() async -> [WindowInfo]

    /// Resizes a window and returns the size it ended up with, which can differ from the
    /// requested one because apps enforce their own minimum, maximum and step sizes.
    func resize(_ id: WindowInfo.ID, to size: CGSize) async throws -> CGSize
}
