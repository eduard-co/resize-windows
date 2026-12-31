// This file photographs the Debug build, the version of the app for developers: its icon, its main
// window and its live log. The website shows them on its hidden page.
//
// It is never part of the real app. The script take-debug-screenshots.sh puts it in a temporary
// copy of the app, together with DemoWindows.swift, which has the made-up windows and the camera.

#if DEBUG
import AppKit
import SwiftUI

// MARK: - The pretend windows

/// Stands in for the part of the app that finds and resizes real windows. It starts with the
/// made-up windows from DemoWindows.swift and remembers what the app does with them, so that the
/// live log has something to tell. It never looks at the Mac's real windows.
///
/// "WindowManaging" is the app's own list of things such a part must be able to do. An "actor" lets
/// only one part of the app in at a time, so the list can't get mixed up.
actor DemoDebugWindowManager: WindowManaging {
    /// The pretend windows as they are now.
    private var current = DemoWindowManager.windows

    /// The displays the app gets to see: the pretend one, and a second one when the Debug menu
    /// pretends that a monitor is plugged in. "@MainActor" means that this runs in the part of the
    /// app that draws the screen.
    @MainActor static func displays() -> [Display] {
        let display = DemoWindowManager.windows[0].display
        return DebugOptions.apply(DebugOptions.shared.pretence, to: display.map { [$0] } ?? [])
    }

    // The four things the app may ask for. Only the list above changes, never a real window.

    func listWindows() async -> [WindowInfo] {
        await pretendToWork(milliseconds: 10...30)
        return current
    }

    /// Waits a moment. A made-up window answers at once, but a real app needs some time. The times
    /// in the log are therefore made up as well, and say nothing about how fast the app is.
    private func pretendToWork(milliseconds: ClosedRange<Int>) async {
        try? await Task.sleep(for: .milliseconds(Int.random(in: milliseconds)))
    }

    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize {
        await pretendToWork(milliseconds: 60...120)

        guard let window = current.first(where: { $0.id == id }) else {
            throw WindowError.windowClosed
        }

        // Terminal only stops at whole letters, as the real one does. Here a letter is 7 points
        // wide and 14 high, and the edges of the window take 6 and 34. "rounded(.down)" leaves out
        // the part of a letter that doesn't fit.
        var size = size
        if window.appName == "Terminal" {
            size.width = 6 + ((size.width - 6) / 7).rounded(.down) * 7
            size.height = 34 + ((size.height - 34) / 14).rounded(.down) * 14
        }

        guard let display = window.display else { throw WindowError.windowClosed }
        let frame = ScreenGeometry.frame(
            for: size, near: window.frame.origin, in: display.visibleFrame, centered: centered)
        return try await move(id, to: frame).size
    }

    func openWindows() async -> Set<WindowInfo.ID> { Set(current.map(\.id)) }

    func move(_ id: WindowInfo.ID, to frame: CGRect) async throws -> CGRect {
        guard let index = current.firstIndex(where: { $0.id == id }) else {
            throw WindowError.windowClosed
        }

        // A window's details can't be changed, so put a new one with the same id in its place.
        let old = current[index]
        current[index] = WindowInfo(
            id: old.id, processID: old.processID, appName: old.appName, title: old.title,
            frame: frame, display: old.display, isMinimized: old.isMinimized,
            isFullScreen: old.isFullScreen, isResizable: old.isResizable)
        return frame
    }
}

// MARK: - Taking the pictures

/// An "extension" adds something to a type from another file. Here that is the photographer from
/// DemoWindows.swift, so this file can use its camera and its helpers.
extension DemoPhotographer {
    /// Takes the pictures and quits. "Task" does it in the background, so the app can go on
    /// drawing.
    static func startDebug(model: AppModel) {
        Task {
            do {
                try await takeDebugPictures(model)

                // `exit(0)` tells the script that all went well, and `exit(1)` that it didn't.
                exit(0)
            } catch {
                let text = (error as? Problem)?.text ?? error.localizedDescription
                FileHandle.standardError.write(Data("The demo app stopped: \(text)\n".utf8))
                exit(1)
            }
        }
    }

    /// Takes all the pictures, one after the other.
    private static func takeDebugPictures(_ model: AppModel) async throws {
        // The website needs pictures with two pixels for every point.
        guard let screen = NSScreen.screens.first(where: { $0.backingScaleFactor == 2 }) else {
            throw Problem(text: "connect a sharp (Retina) display first")
        }

        // The main window in Romanian, if the script asked for that. In English it looks exactly like
        // the normal app's, which take-screenshots.sh photographs.
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        if language != "en" {
            try await photographMain(model, on: screen, name: "debug-main-\(language)")
            return
        }

        // The icon and the log are the same in every language.
        try saveIcon(as: "debug-icon.png")

        // The app only looks for windows while its own window is open. After that, hide it while
        // the log fills up, and give the keyboard back in the meantime.
        try await wait("the window list stayed empty") { model.hasScanned }
        NSApp.hide(nil)
        try await fillLog(model)
        NSApp.unhide(nil)

        // The live log, in its normal size. The mouse goes straight through it.
        DebugLogWindow.show()
        guard let log = NSApp.windows.first(where: { $0.title == "Live Log" }) else {
            throw Problem(text: "the live log didn't open")
        }
        log.ignoresMouseEvents = true
        center(log, on: screen)
        try await giveKeyboard(to: log)
        try await photographBothLooks(log, name: "debug-log")
        log.orderOut(nil)
    }

    /// Does things with the pretend windows, so that the app writes about them in the live log.
    private static func fillLog(_ model: AppModel) async throws {
        // The numbers are places in the list of pretend windows: Safari, Notes and Terminal.
        for (index, size) in [
            (0, Resolution(1440, 900)), (1, Resolution(1024, 768)), (4, Resolution(800, 600)),
        ] {
            model.selection = DemoWindowManager.windows[index].id
            await model.resizeSelectedWindow(to: size)
            try await Task.sleep(for: .milliseconds(700))
        }

        // "Remember windows per display" looks at the windows about every two seconds. Give it time
        // to remember these sizes, then plug in a pretend monitor and take it away again.
        try await Task.sleep(for: .seconds(7))
        DebugOptions.shared.change(to: .extraMonitor)
        try await Task.sleep(for: .seconds(7))
        DebugOptions.shared.change(to: .nothing)

        // Now it puts the windows back, which is the last thing we want to see in the log.
        try await wait("the windows weren't put back after the pretend monitor") {
            DebugLog.shared.lines.contains { $0.text.contains("asked to move") }
        }
        try await Task.sleep(for: .seconds(1))
    }

    /// Saves the app's own icon, 512 pixels wide and high, as macOS draws it.
    private static func saveIcon(as name: String) throws {
        let icon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        let area = CGRect(x: 0, y: 0, width: 512, height: 512)
        guard
            let colours = CGColorSpace(name: CGColorSpace.sRGB),
            let canvas = CGContext(
                data: nil, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 0,
                space: colours, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Problem(text: "couldn't prepare \(name)") }

        // Tell macOS to draw on our canvas instead of on the screen.
        NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
        icon.draw(in: area)
        NSGraphicsContext.current = nil

        guard let image = canvas.makeImage() else { throw Problem(text: "couldn't draw the icon") }
        try save(image, as: name)
    }
}
#endif
