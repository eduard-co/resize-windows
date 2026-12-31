// Runs the icon in the menu bar and the pop-up that opens under it.
//
// SwiftUI has a ready-made menu bar item, but it can't make a pop-up grow out of the icon. So this
// file uses AppKit, Apple's older toolkit for Mac apps, for the icon and for an invisible window
// under it. What you see inside that window is in Views/MenuBarPopup.swift.

import AppKit
import Combine
import SwiftUI

/// What the pop-up needs to remember. "ObservableObject" and "@Published" mean that the pop-up
/// redraws by itself when one of these changes.
final class PopupState: ObservableObject {
    /// True while the pop-up is open. Changing it plays the opening or closing animation.
    @Published var isOpen = false

    /// False for the list of windows, true for the page of the window that was picked.
    @Published var showsWindow = false

    /// Where the icon is above the pop-up: 0 is the pop-up's left edge and 1 its right edge.
    @Published var iconPosition: CGFloat = 0.5
}

/// Shows the menu bar icon, and opens and closes the pop-up.
final class MenuBarController: NSObject {
    /// The icon in the menu bar. AppKit calls it a status item.
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    /// Whether the pop-up is open, and which page it shows.
    private let state = PopupState()

    /// The invisible window that holds the pop-up.
    private let panel: PopupPanel

    /// Things that watch for clicks elsewhere. They only exist while the pop-up is open.
    private var clickMonitors: [Any] = []

    /// True from the click that opens the pop-up until something closes it. The animation starts a
    /// moment after that click, so `state.isOpen` alone can't tell.
    private var isShown = false

    /// `openApp` is a piece of code to run when someone clicks "Open Resize Windows", and
    /// `openSettings` is the same for the gear.
    init(
        model: AppModel, openApp: @escaping () -> Void, openSettings: @escaping () -> Void
    ) {
        panel = PopupPanel()
        super.init()

        // "[weak self]" means: use this controller if it still exists, but don't keep it alive.
        let popup = MenuBarPopup(
            state: state,
            openApp: { [weak self] in
                self?.close()
                openApp()
            },
            openSettings: { [weak self] in
                self?.close()
                openSettings()
            },
            close: { [weak self] in self?.close() }
        )

        // A "hosting view" lets a SwiftUI view live inside an AppKit window. It is made once and
        // kept, so that the pop-up is ready before the first click.
        let hostingView = NSHostingView(rootView: popup.environmentObject(model))

        // The window has a fixed size, so it must not follow the size of what is inside it.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        panel.onEscape = { [weak self] in self?.close() }

        // The Debug build, the version for developers, gets a hammer. That way you can tell the two
        // apart when both are running.
        #if DEBUG
        let symbol = "hammer"
        #else
        let symbol = "macwindow"
        #endif

        // The picture comes with macOS. The description is for VoiceOver, which reads the screen
        // aloud.
        statusItem.button?.image = NSImage(
            systemSymbolName: symbol, accessibilityDescription: "Resize Windows")
        if #available(macOS 27.0, *) {
            // Since macOS 27, the menu bar itself says when to show and hide something custom.
            statusItem.expandedInterfaceDelegate = self
        } else {
            statusItem.button?.target = self
            statusItem.button?.action = #selector(toggle)
        }

        // Close when the person switches to another app or another desktop.
        let notifications = NSWorkspace.shared.notificationCenter
        notifications.addObserver(
            self, selector: #selector(appWasActivated),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        notifications.addObserver(
            self, selector: #selector(close),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    /// Closes the pop-up when another app comes to the front.
    @objc private func appWasActivated(_ notification: Notification) {
        // The message says which app it is about.
        let app =
            notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication

        // Opening the pop-up can bring our own app to the front. Closing it then would make it
        // disappear right after the click.
        if app != .current { close() }
    }

    /// A click on the icon opens the pop-up, and a second click closes it. "@objc" lets AppKit,
    /// which is written in an older language, call this.
    @objc private func toggle() {
        if isShown { close() } else { show() }
    }

    /// Closes the pop-up, whatever the reason.
    @objc func close() {
        if #available(macOS 27.0, *) {
            // Tells the menu bar that we are done, so that it stops highlighting the icon.
            statusItem.expandedInterfaceSession?.cancel()
        }

        hide()
    }

    /// Puts the invisible window under the icon and starts the animation.
    private func show() {
        // "guard" stops here if the pop-up is open already, or if the icon can't be found.
        guard !isShown, let iconFrame, let screen = screen(with: iconFrame) else { return }
        isShown = true

        // Work out where the window goes, and put it there.
        let placement = PopupPlacement(iconFrame: iconFrame, screen: screen.visibleFrame)
        panel.setFrame(placement.windowFrame, display: true)
        state.iconPosition = placement.iconPosition

        // Always start with the list, even if a window's page was open last time.
        state.showsWindow = false

        // "Key" means that the window gets what you type, such as Escape.
        panel.makeKeyAndOrderFront(nil)
        watchForClicksElsewhere()

        // Wait for the next moment, so that the small starting size is drawn first. Without a
        // starting size there would be nothing to grow from.
        DispatchQueue.main.async { [self] in
            guard isShown else { return }
            if #unavailable(macOS 27.0) { statusItem.button?.highlight(true) }
            withAnimation(PopupStyle.opening) { state.isOpen = true }
        }
    }

    /// Plays the closing animation and then takes the invisible window away.
    private func hide() {
        clickMonitors.forEach(NSEvent.removeMonitor)
        clickMonitors = []

        // Nothing more to do if the pop-up is closed already.
        guard isShown else { return }
        isShown = false
        if #unavailable(macOS 27.0) { statusItem.button?.highlight(false) }
        withAnimation(PopupStyle.closing) { state.isOpen = false }

        DispatchQueue.main.asyncAfter(deadline: .now() + PopupStyle.closingTime) { [self] in
            // Skip this if the pop-up was opened again in the meantime.
            if !isShown { panel.orderOut(nil) }
        }
    }

    /// Closes the pop-up on a click outside it, like a menu.
    private func watchForClicksElsewhere() {
        // Stop any old ones first, so that there is never more than one set.
        clickMonitors.forEach(NSEvent.removeMonitor)

        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        clickMonitors = [
            // Clicks in other apps. A click on the icon is left alone, because it already closes
            // the pop-up. Handling it twice would open the pop-up again.
            NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
                guard let self, iconFrame?.contains(NSEvent.mouseLocation) != true else { return }
                close()
            },

            // Clicks in this app's own window.
            NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
                if let self, event.window !== panel, event.window !== statusItem.button?.window {
                    close()
                }

                return event
            },
        ].compactMap { $0 }
    }

    /// Where the icon is on the screen.
    private var iconFrame: CGRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }

        // The button only knows its place in its own window, so translate that to the screen.
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    /// The screen the icon is on. With several screens, each one can have a menu bar.
    private func screen(with iconFrame: CGRect) -> NSScreen? {
        let middle = CGPoint(x: iconFrame.midX, y: iconFrame.midY)
        return NSScreen.screens.first { $0.frame.contains(middle) } ?? NSScreen.main
    }
}

/// How macOS 27 and later tell us to show and hide the pop-up.
@available(macOS 27.0, *)
extension MenuBarController: NSStatusItemExpandedInterfaceDelegate {
    /// The icon was clicked, so show the pop-up.
    func statusItem(
        _ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession
    ) {
        show()
    }

    /// The menu bar is done with us, for example because the icon was clicked again.
    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        hide()
    }
}

/// Works out where the pop-up goes. It is separate from the rest so that it can be tested without
/// a real menu bar. On a Mac's screen, a bigger y is further UP here.
nonisolated struct PopupPlacement: Equatable {
    /// The invisible window. It is bigger than the pop-up, to leave room for its shadow and for
    /// the small bounce at the end of the animation.
    let windowFrame: CGRect

    /// See `PopupState.iconPosition`.
    let iconPosition: CGFloat

    /// Needs to know where the icon is, and which part of the screen is free.
    init(iconFrame: CGRect, screen: CGRect) {
        let width = PopupStyle.width

        // Centered under the icon, but at least 12 points away from the sides of the screen.
        let left = min(max(iconFrame.midX - width / 2, screen.minX + 12), screen.maxX - 12 - width)

        // Never taller than the room between the icon and the bottom of the screen.
        let height = min(PopupStyle.windowHeight, iconFrame.minY - screen.minY)

        windowFrame = CGRect(
            x: left - PopupStyle.margin,
            y: iconFrame.minY - height,
            width: width + 2 * PopupStyle.margin,
            height: height)

        iconPosition = (iconFrame.midX - left) / width
    }
}

/// The invisible window that holds the pop-up. A "panel" is a small helper window. This one has no
/// frame, title or background, and using it doesn't take you out of the app you are working in.
private final class PopupPanel: NSPanel {
    /// A piece of code to run when someone presses Escape.
    var onEscape: () -> Void = {}

    /// Makes the window. It has no size yet, because that depends on where the icon is.
    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)

        // See-through, so that only the pop-up itself is visible.
        isOpaque = false
        backgroundColor = .clear

        // The pop-up draws its own shadow.
        hasShadow = false

        // We play our own animation.
        animationBehavior = .none

        // In front of normal windows, like a menu.
        level = .popUpMenu

        // Show it on the current desktop, also above a full-screen app.
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    /// A window without a frame normally can't receive typing. Allow it, for Escape and Tab.
    override var canBecomeKey: Bool { true }

    /// macOS calls this when someone presses Escape.
    override func cancelOperation(_ sender: Any?) { onEscape() }
}
