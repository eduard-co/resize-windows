// This file photographs the extras of the Debug build, the version of the app for developers: its
// icon, its live log and its menu. The website shows them on its hidden page.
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
        try await wait("another app kept the keyboard, so the window didn't look active") {
            NSApp.activate(ignoringOtherApps: true)
            log.makeKeyAndOrderFront(nil)
            return NSApp.isActive && log.isKeyWindow
        }
        try await photographBothLooks(log, name: "debug-log")
        log.orderOut(nil)

        // The menu, only in light. `appearance` is macOS's word for light or dark.
        NSApp.appearance = NSAppearance(named: .aqua)
        try await photographMenu(on: screen)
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

    /// The Debug menu from the top of the screen.
    private static var debugMenu: NSMenu? {
        NSApp.mainMenu?.items.first { $0.title == "Debug" }?.submenu
    }

    /// Opens the Debug menu with its "Pretend Displays" part, and takes a picture of both.
    private static func photographMenu(on screen: NSScreen) async throws {
        guard debugMenu != nil else { throw Problem(text: "there is no Debug menu") }

        // A menu is made of glass, which takes on the look of what is behind it. So first put a
        // plain light window there, on the half of the screen without the real pointer, which would
        // highlight things. It isn't in the picture.
        let free = screen.visibleFrame
        let isOnLeft = NSEvent.mouseLocation.x < free.midX
        let table = plainPanel(
            CGRect(x: isOnLeft ? free.midX + 20 : free.minX + 20, y: free.midY - 250,
                width: 800, height: 500))
        table.backgroundColor = .white
        table.orderFront(nil)
        defer { table.orderOut(nil) }

        // The app waits until a menu is closed again. By starting it from the "run loop", the list
        // of things the app does next, the lines below still get their turn.
        RunLoop.main.perform {
            MainActor.assumeIsolated {
                let place = CGPoint(x: 100, y: 400)
                _ = debugMenu?.popUp(positioning: nil, at: place, in: table.contentView)
            }
        }

        // `defer` closes the menu at the end, also when something goes wrong.
        defer { debugMenu?.cancelTracking() }
        try await wait("the Debug menu didn't open") { !openMenus().isEmpty }

        // Walk to the second item and open it, with the arrow keys: down, down, right. These are
        // pretend key presses that only this app gets. The numbers are the keys' codes.
        for (code, character) in [
            (125, NSDownArrowFunctionKey), (125, NSDownArrowFunctionKey),
            (124, NSRightArrowFunctionKey),
        ] {
            press(UInt16(code), character)
            try await Task.sleep(for: .milliseconds(250))
        }
        try await wait("the Pretend Displays menu didn't open") { openMenus().count == 2 }
        try await Task.sleep(for: .milliseconds(500))

        // Menus are made of glass too, so put a plain window of the same shape behind them. The
        // first picture is only there to find out the shape.
        let menus = openMenus()
        let alone = try picture(ofNumbers: menus.map(\.number))
        let backing = try makeBacking(shapedLike: alone, at: menus)
        backing.orderFront(nil)
        defer { backing.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(500))

        let all = menus.map(\.number) + [backing.windowNumber]
        try save(picture(ofNumbers: all), as: "debug-menu.png")
    }

    /// Presses a key, only for this app.
    private static func press(_ code: UInt16, _ character: Int) {
        let text = UnicodeScalar(character).map { String(Character($0)) } ?? ""
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
            characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)
        if let event { NSApp.postEvent(event, atStart: false) }
    }

    /// Finds the menus that this app has open now: the number of each one's window, and where it
    /// is. macOS measures these places from the top of the main screen.
    private static func openMenus() -> [(number: Int, frame: CGRect)] {
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
        return (list as? [[CFString: Any]] ?? []).compactMap { window in
            guard
                window[kCGWindowOwnerPID] as? pid_t == ProcessInfo.processInfo.processIdentifier,
                window[kCGWindowLayer] as? Int == Int(CGWindowLevelForKey(.popUpMenuWindow)),
                let number = window[kCGWindowNumber] as? Int,
                let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return (number, frame)
        }
    }

    /// Makes a plain window with the same shape as a picture of the menus.
    private static func makeBacking(
        shapedLike picture: CGImage, at menus: [(number: Int, frame: CGRect)]
    ) throws -> NSWindow {
        // The smallest rectangle around all the menus. macOS measures windows from the bottom of
        // the main screen, so turn it over.
        let all = menus.dropFirst().reduce(menus[0].frame) { $0.union($1.frame) }
        let frame = ScreenGeometry.flipped(
            all, primaryDisplayHeight: NSScreen.screens[0].frame.height)

        // Fill the picture with one colour, but only where the menus are. "sourceIn" means: keep
        // the old shape, and use the new colour.
        guard
            let canvas = CGContext(
                data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Problem(text: "couldn't draw the shape of the menu") }
        let area = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        canvas.draw(picture, in: area)
        canvas.setBlendMode(.sourceIn)
        canvas.setFillColor(CGColor(gray: 1, alpha: 1))
        canvas.fill(area)
        guard let shape = canvas.makeImage() else {
            throw Problem(text: "couldn't draw the shape of the menu")
        }

        let backing = plainPanel(frame)
        let view = NSImageView(image: NSImage(cgImage: shape, size: frame.size))
        view.imageScaling = .scaleAxesIndependently
        backing.contentView = view
        return backing
    }

    /// Makes an empty, see-through window, one step below the menus so that it is behind them.
    private static func plainPanel(_ frame: CGRect) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(NSWindow.Level.popUpMenu.rawValue - 1)
        return panel
    }

    /// Takes a picture of our own windows by their numbers, with nothing else in it.
    /// DemoWindows.swift explains the macOS function that this uses.
    private static func picture(ofNumbers windows: [Int]) throws -> CGImage {
        guard
            let found = dlsym(
                UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray")
        else { throw Problem(text: "this macOS can't take the picture") }
        let takePicture = unsafeBitCast(found, to: TakePicture.self)

        // The function wants the plain numbers, one after the other in memory.
        var numbers = windows.map { UnsafeRawPointer(bitPattern: $0) }
        let options: CGWindowImageOption = [.boundsIgnoreFraming, .bestResolution]
        guard
            let list = CFArrayCreate(nil, &numbers, numbers.count, nil),
            let image = takePicture(.null, list, options.rawValue)?.takeRetainedValue()
        else { throw Problem(text: "macOS gave no picture") }
        return image
    }
}
#endif
