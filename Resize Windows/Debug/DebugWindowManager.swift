// Writes down everything the app does with other apps' windows, for the live log. It is only in the
// Debug build, the version for developers.
//
// It stands between the app and the real window manager, like someone who listens in on a phone
// call: it passes on every question and every answer unchanged, and takes notes.

#if DEBUG
import CoreGraphics
import Foundation

/// A window manager that asks the real one to do the work, and logs what came out of it.
/// See WindowManaging.swift for what each function is for.
nonisolated struct DebugWindowManager: WindowManaging {
    /// The one that does the work.
    let real: any WindowManaging

    func listWindows() async -> [WindowInfo] {
        // A clock that measures how long something takes.
        let clock = ContinuousClock()
        let start = clock.now
        let windows = await real.listWindows()

        await DebugLog.shared.scanned(windows, took: clock.now - start)
        return windows
    }

    func openWindows() async -> Set<WindowInfo.ID> { await real.openWindows() }

    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize {
        let clock = ContinuousClock()
        let start = clock.now

        // "do" tries something that can go wrong. If it does, we jump to "catch" below.
        do {
            let actual = try await real.resize(id, to: size, centered: centered)
            await DebugLog.shared.resized(id, asked: size, got: actual, took: clock.now - start)
            return actual
        } catch {
            await DebugLog.shared.failed(id, "asked for \(size.text)", error)

            // Pass the problem on, so that the app can tell the person about it.
            throw error
        }
    }

    func move(_ id: WindowInfo.ID, to frame: CGRect) async throws -> CGRect {
        do {
            let actual = try await real.move(id, to: frame)
            await DebugLog.shared.moved(id, asked: frame, got: actual)
            return actual
        } catch {
            await DebugLog.shared.failed(id, "asked to move to \(frame.text)", error)
            throw error
        }
    }
}

// An "extension" adds something new to a type that already exists. These turn sizes, places and
// times into text for the log.

nonisolated extension CGSize {
    /// Such as "800 × 600".
    var text: String { "\(Int(width.rounded())) × \(Int(height.rounded()))" }
}

nonisolated extension CGRect {
    /// Such as "800 × 600 at 20, 45".
    var text: String { "\(size.text) at \(Int(minX.rounded())), \(Int(minY.rounded()))" }
}

nonisolated extension Duration {
    /// In thousandths of a second.
    var milliseconds: Double { self / .milliseconds(1) }

    /// Such as "12 ms".
    var text: String { "\(Int(milliseconds.rounded())) ms" }
}
#endif
