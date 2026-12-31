// This file turns a temporary copy of Resize Windows into a demo that photographs itself for the
// website. The windows in its list are made up, so nothing private can end up in a picture.
//
// It is never part of the real app. The script next to it, take-screenshots.sh, puts it in a copy
// of the app, takes the pictures and throws the copy away.

import AppKit
import SwiftUI

/// Where the pretend pointer is. Nobody moves a mouse while the pictures are taken, so the script
/// makes the app start with these things highlighted.
///
/// An "enum" without choices is simply a name to keep things under. "nonisolated" means that every
/// part of the app may use it, not only the part that draws the screen.
nonisolated enum DemoPointer {
    /// The size under the pointer, in the main window and in the pop-up.
    static let size: Resolution? = Resolution(1440, 900)

    /// The title of the window under the pointer, in the pop-up's list.
    static let row = "Packing list"

    /// May the real pointer highlight things too? No: it could be resting on the demo's window.
    static let followsMouse = false
}

// MARK: - The pretend windows

/// Stands in for the part of the app that finds and resizes real windows. It always gives the same
/// made-up list and never looks at the Mac's real windows.
///
/// "WindowManaging" is the app's own list of things such a part must be able to do. "Sendable" is
/// a promise that several parts of the app can safely use it at the same time.
nonisolated struct DemoWindowManager: WindowManaging {
    /// An app that owns one of the pretend windows.
    private struct DemoApp {
        /// The name in the list.
        let name: String

        /// The app's official name inside macOS. It helps us find the app, and so its icon.
        let bundleID: String
    }

    /// The apps. A window finds its app by its position here, starting at 0.
    private static let apps = [
        DemoApp(name: "Safari", bundleID: "com.apple.Safari"),
        DemoApp(name: "Notes", bundleID: "com.apple.Notes"),
        DemoApp(name: "Pages", bundleID: "com.apple.Pages"),
        DemoApp(name: "Preview", bundleID: "com.apple.Preview"),
        DemoApp(name: "Terminal", bundleID: "com.apple.Terminal"),
        DemoApp(name: "TV", bundleID: "com.apple.TV"),
        DemoApp(name: "Mail", bundleID: "com.apple.mail"),
    ]

    /// The pretend display. The menu bar takes 37 points at the top and the Dock 75 at the bottom.
    /// A "point" is the unit macOS measures in: two pixels wide on a sharp display.
    private static let display = Display(
        id: "demo",
        frame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
        visibleFrame: CGRect(x: 0, y: 37, width: 1728, height: 1005))

    /// The pretend windows, in the order of the list.
    static let windows = [
        window(0, "Tide times", 1280, 800),
        window(1, "Packing list", 900, 640),
        window(2, "Bake sale poster", 1024, 768),
        window(3, "Floor plan.pdf", 760, 900),
        window(4, "projects", 820, 520),
        window(5, "Lighthouses at night", 1728, 1117, isFullScreen: true),
        window(6, "Drafts", 1000, 700, isMinimized: true),
    ]

    /// Makes one pretend window, in the middle of the pretend display.
    private static func window(
        _ app: Int, _ title: String, _ width: Double, _ height: Double,
        isMinimized: Bool = false, isFullScreen: Bool = false
    ) -> WindowInfo {
        let size = CGSize(width: width, height: height)
        let origin = ScreenGeometry.centeredOrigin(for: size, in: display.visibleFrame)

        // A window in full screen covers the whole display, the menu bar too.
        let frame = isFullScreen ? display.frame : CGRect(origin: origin, size: size)

        // Every running program has a number, the "process id". These programs don't run, so we
        // use the position in the list of apps instead.
        return WindowInfo(
            id: UUID(), processID: pid_t(app), appName: apps[app].name, title: title,
            frame: frame, display: display, isMinimized: isMinimized, isFullScreen: isFullScreen,
            isResizable: true)
    }

    /// The icon of an app, read from the app on this Mac. `nil` means that the app isn't here.
    static func icon(for processID: pid_t) -> NSImage? {
        guard
            apps.indices.contains(Int(processID)),
            let app = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: apps[Int(processID)].bundleID)
        else { return nil }
        return NSWorkspace.shared.icon(forFile: app.path)
    }

    /// The names of the apps whose icon can't be found on this Mac.
    static var missingApps: [String] {
        apps.indices.filter { icon(for: pid_t($0)) == nil }.map { apps[$0].name }
    }

    // The four things the app may ask for. Nothing is ever really moved or resized.

    func listWindows() async -> [WindowInfo] { Self.windows }

    func resize(_ id: WindowInfo.ID, to size: CGSize, centered: Bool) async throws -> CGSize {
        size
    }

    func openWindows() async -> Set<WindowInfo.ID> { Set(Self.windows.map(\.id)) }

    func move(_ id: WindowInfo.ID, to frame: CGRect) async throws -> CGRect { frame }
}

// MARK: - Taking the pictures

/// Shows the main window, the pop-up and the settings, takes their pictures and quits.
enum DemoPhotographer {
    /// A reason to stop. The script shows the text.
    private struct Problem: Error { let text: String }

    /// The folder for the pictures. The script passes it when it starts the app.
    private static var folder: URL {
        URL(fileURLWithPath: UserDefaults.standard.string(forKey: "DemoFolder") ?? "/nowhere")
    }

    /// Starts the work. "Task" does it in the background, so the app can go on drawing.
    static func start(model: AppModel) {
        Task {
            do {
                try await takePictures(model)
                exit(0)
            } catch {
                // `exit(1)` tells the script that something went wrong.
                let text = (error as? Problem)?.text ?? error.localizedDescription
                FileHandle.standardError.write(Data("The demo app stopped: \(text)\n".utf8))
                exit(1)
            }
        }
    }

    /// Takes all the pictures, one after the other.
    private static func takePictures(_ model: AppModel) async throws {
        let missing = DemoWindowManager.missingApps
        guard missing.isEmpty else {
            throw Problem(text: "these apps are needed for their icons: \(missing)")
        }

        // The website needs pictures with two pixels for every point.
        guard let screen = NSScreen.screens.first(where: { $0.backingScaleFactor == 2 }) else {
            throw Problem(text: "connect a sharp (Retina) display first")
        }

        try await photographMain(model, on: screen, name: "main")

        // The pop-up's two pages. Each gets a new window, so that nothing of the last page is left.
        for (name, showsWindow) in [("popup-list", false), ("popup-window", true)] {
            let popup = makePopup(model, showsWindow: showsWindow)
            let backing = makeBacking(for: popup)
            center(popup, on: screen)
            backing.setFrame(popup.frame, display: true)
            backing.orderFront(nil)
            popup.makeKeyAndOrderFront(nil)
            try await photographBothLooks(popup, on: backing, name: name)
            popup.orderOut(nil)
            backing.orderOut(nil)
        }

        // Last, because the sizes that it adds would show up in the other pictures too.
        try await photographSettings(model, on: screen)
    }

    /// Takes the pictures of the main window.
    private static func photographMain(
        _ model: AppModel, on screen: NSScreen, name: String
    ) async throws {
        // The main window. It is there as soon as the app has started, but its list is empty for a
        // moment. The mouse goes straight through it, so the real pointer can't highlight anything.
        try await wait("the main window didn't open") { NSApp.contentWindow?.isVisible == true }
        guard let main = NSApp.contentWindow else { return }
        main.ignoresMouseEvents = true
        center(main, on: screen)
        try await wait("the window list stayed empty") { model.hasScanned }
        model.selection = DemoWindowManager.windows[0].id

        try await giveKeyboard(to: main)

        // Give the list the keyboard, as a click on a window in it would. In macOS's words, the
        // part of a window that has the keyboard is its "first responder", and a list is a
        // "table view".
        guard let list = tableView(in: main.contentView) else {
            throw Problem(text: "the main window has no list")
        }
        main.makeFirstResponder(list)

        try await photographBothLooks(main, name: name)
    }

    /// Takes the pictures of the settings, open on the Sizes tab. It has some sizes of its own by
    /// then, and two ready-made ones are turned off.
    private static func photographSettings(_ model: AppModel, on screen: NSScreen) async throws {
        for size in [Resolution(1000, 1000), Resolution(1080, 1350), Resolution(1200, 628)] {
            model.sizes.add(size)
        }
        model.sizes.show(Resolution(1400, 1050), false)
        model.sizes.show(Resolution(1366, 768), false)

        // The window opens on the tab that was used last. The Sizes tab is number 1, because
        // computers start counting at 0.
        UserDefaults.standard.set(1, forKey: "settingsTab")
        let settings = SettingsWindow(model: model)
        settings.show()
        try await wait("the settings didn't open") { NSApp.settingsWindow?.isVisible == true }
        guard let window = NSApp.settingsWindow else { return }
        window.ignoresMouseEvents = true
        center(window, on: screen)
        try await giveKeyboard(to: window)

        // Don't put the typing cursor in one of the boxes: it blinks.
        window.makeFirstResponder(nil)
        try await photographBothLooks(window, name: "settings-sizes")
        window.close()
    }

    /// Puts one of our windows in front, so that it gets the keyboard and looks active.
    private static func giveKeyboard(to window: NSWindow) async throws {
        try await wait("another app kept the keyboard, so the window didn't look active") {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return NSApp.isActive && window.isKeyWindow
        }
    }

    /// Looks for the list in a part of a window, and in all the parts inside that part.
    private static func tableView(in view: NSView?) -> NSTableView? {
        if let table = view as? NSTableView { return table }
        return view?.subviews.lazy.compactMap { tableView(in: $0) }.first
    }

    /// Makes the window that holds the pop-up. The app does this in MenuBarController.swift, where
    /// it also adds an icon to the menu bar. The demo leaves that icon out.
    private static func makePopup(_ model: AppModel, showsWindow: Bool) -> NSWindow {
        let state = PopupState()
        state.isOpen = true
        state.showsWindow = showsWindow
        let content = MenuBarPopup(state: state, openApp: {}, openSettings: {}, close: {})
            .environmentObject(model)

        // The real pop-up's window is much taller than what is in it, and the rest is see-through.
        // Here it is only as tall as needed, plus room for the shadow at the bottom.
        let view = NSHostingView(rootView: content)
        let height = view.fittingSize.height + shadowRoom
        view.sizingOptions = []

        let popup = DemoPanel(
            contentRect: CGRect(
                x: 0, y: 0, width: PopupStyle.width + 2 * PopupStyle.margin, height: height),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        popup.isReleasedWhenClosed = false
        popup.isOpaque = false
        popup.backgroundColor = .clear
        popup.hasShadow = false
        popup.level = .popUpMenu
        popup.ignoresMouseEvents = true
        popup.contentView = view
        return popup
    }

    /// The room under the pop-up for its shadow.
    private static let shadowRoom: CGFloat = 48

    /// Makes a plain window to put behind the pop-up. The pop-up is made of see-through "glass",
    /// which looks dull with nothing behind it, and the desktop must not show. This window has
    /// exactly the shape of the pop-up, so everything around it stays transparent.
    private static func makeBacking(for popup: NSWindow) -> NSWindow {
        let shape = RoundedRectangle(cornerRadius: PopupStyle.cornerRadius, style: .continuous)
            .fill(Color(nsColor: .windowBackgroundColor))
            .padding(.top, PopupStyle.topGap)
            .padding(.bottom, shadowRoom)
            .padding(.horizontal, PopupStyle.margin)

        let backing = NSPanel(
            contentRect: popup.frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        backing.isReleasedWhenClosed = false
        backing.isOpaque = false
        backing.backgroundColor = .clear
        backing.hasShadow = false
        backing.level = .popUpMenu
        backing.ignoresMouseEvents = true
        backing.contentView = NSHostingView(rootView: shape)
        return backing
    }

    /// Takes a picture of a window in light and in dark, with another window behind it if needed.
    /// `appearance` is macOS's word for light or dark.
    private static func photographBothLooks(
        _ window: NSWindow, on backing: NSWindow? = nil, name: String
    ) async throws {
        for (look, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)

            // Give the change a moment to finish, including its animations.
            try await Task.sleep(for: .seconds(1))
            guard window.isKeyWindow else {
                throw Problem(text: "\(name) lost the keyboard; try again without typing")
            }
            try save(picture(of: [window, backing].compactMap { $0 }), as: "\(name)-\(look).png")
        }
    }

    /// Puts a window in the middle of a screen.
    private static func center(_ window: NSWindow, on screen: NSScreen) {
        let free = screen.visibleFrame
        window.setFrameOrigin(
            CGPoint(
                x: (free.midX - window.frame.width / 2).rounded(),
                y: (free.midY - window.frame.height / 2).rounded()))
    }

    /// Waits until something is true, for at most ten seconds.
    private static func wait(_ problem: String, until isTrue: () -> Bool) async throws {
        for _ in 0..<50 {
            if isTrue() { return }
            try await Task.sleep(for: .milliseconds(200))
        }
        throw Problem(text: problem)
    }

    /// The macOS function that takes a picture of chosen windows, and only of those. An app may use
    /// it for its own windows without the Screen Recording permission. Apple hides it from new
    /// apps, so we look it up by its name while the demo runs.
    private typealias TakePicture = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?

    /// Takes a picture of our own windows, with nothing else in it.
    private static func picture(of windows: [NSWindow]) throws -> CGImage {
        let name = "CGWindowListCreateImageFromArray"
        guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else {
            throw Problem(text: "this macOS no longer has \(name)")
        }
        let takePicture = unsafeBitCast(found, to: TakePicture.self)

        // The function wants a list of plain window numbers.
        var numbers = windows.map { UnsafeRawPointer(bitPattern: $0.windowNumber) }
        let options: CGWindowImageOption = [.boundsIgnoreFraming, .bestResolution]
        guard
            let list = CFArrayCreate(nil, &numbers, numbers.count, nil),
            let image = takePicture(.null, list, options.rawValue)?.takeRetainedValue()
        else { throw Problem(text: "macOS gave no picture") }
        return image
    }

    /// Saves a picture as a PNG file, in the colours that every browser understands ("sRGB").
    private static func save(_ image: CGImage, as name: String) throws {
        guard
            let colours = CGColorSpace(name: CGColorSpace.sRGB),
            let canvas = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: colours,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Problem(text: "couldn't prepare \(name)") }
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))

        guard
            let copy = canvas.makeImage(),
            let data = NSBitmapImageRep(cgImage: copy).representation(using: .png, properties: [:])
        else { throw Problem(text: "couldn't make \(name)") }
        try data.write(to: folder.appendingPathComponent(name))
    }
}

/// A window without a title bar that can still have the keyboard, like the real pop-up.
private final class DemoPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
