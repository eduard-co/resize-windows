// Decides what the main window shows. Before the app is allowed to resize windows, that is a screen
// asking for permission. After that, it is the list of windows with the sizes beside it. This file
// also decides how big the main window itself can be.

// AppKit is Apple's older toolkit for Mac apps. SwiftUI is the newer one, which draws the views.
import AppKit
import SwiftUI

/// Everything inside the main window.
struct ContentView: View {
    /// The app's shared memory. When something in it changes, the window redraws by itself.
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            // macOS only lets this app resize windows after the person allows it.
            if model.hasPermission {
                // A window in two parts: a list on the left, and details about the selected item on
                // the right. "constant" means that the list can't be hidden. The ".task" at the end
                // keeps looking for new and closed windows for as long as this is on screen.
                NavigationSplitView(columnVisibility: .constant(.all)) {
                    WindowListView()
                        .alwaysVisibleSidebar()
                        .navigationSplitViewColumnWidth(Self.listWidth)
                } detail: {
                    // With an exact width, macOS knows how many lines each text needs.
                    details
                        .frame(width: Self.width - Self.listWidth)
                        .frame(maxHeight: .infinity)
                        .toolbar { TitleToolbar(window: model.selectedWindow) }
                }
                .task { await model.watchWindows() }
            } else {
                // Not allowed yet: explain what to do, and keep checking until it is.
                PermissionView()
                    .task { await model.waitForPermission() }
            }
        }
        .frame(width: Self.width)
        .frame(minHeight: Self.minimumHeight, maxHeight: .infinity)
    }

    /// The window always has this width. It leaves enough room for the text in every language, so
    /// check it when you add one.
    private static let width: CGFloat = 940

    /// How much of that width the list on the left gets.
    private static let listWidth: CGFloat = 264

    /// The window can be made taller than this, but not shorter, so that every size on the right
    /// side is always visible. When you add a size to the longest column, add 28.
    private static let minimumHeight: CGFloat = 545

    /// The right side. If a window is selected, it shows the sizes. If not, a short message.
    @ViewBuilder private var details: some View {
        if let window = model.selectedWindow {
            ResolutionPickerView(window: window)
        } else {
            VStack(spacing: 12) {
                if model.hasScanned && model.windows.isEmpty {
                    PlaceholderView(
                        title: "No open windows",
                        message: "Open a window in another app and it will show up here.")
                } else {
                    PlaceholderView(
                        title: "Choose a window",
                        message: "Pick one from the list to see the sizes you can give it.")
                }

                if let status = model.status { StatusView(status: status) }
            }
            .padding()
        }
    }
}

/// A picture with a title and a message, for when there is nothing else to show.
struct PlaceholderView: View {
    var preview = DisplayPreview()
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(spacing: 6) {
            preview
                .frame(maxWidth: 300, maxHeight: 200)
                .padding(.bottom, 16)

            Text(title).font(.title2.weight(.semibold))

            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
        }
    }
}

extension View {
    /// Keeps the list on the left from being hidden, because the window's width depends on it.
    @ViewBuilder fileprivate func alwaysVisibleSidebar() -> some View {
        // macOS adds a button that hides the list. Older versions of macOS can't remove it, but
        // "SidebarLock" makes sure that it does nothing there.
        if #available(macOS 14.0, *) {
            background(SidebarLock()).toolbar(removing: .sidebarToggle)
        } else {
            background(SidebarLock())
        }
    }
}

/// An invisible view that stops the list on the left from being hidden, also by dragging its edge.
/// SwiftUI has no setting for that, so this uses AppKit, Apple's older toolkit underneath it.
private struct SidebarLock: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { LockView() }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class LockView: NSView {
        /// Keeps watching the setting for as long as this view exists.
        private var observation: NSKeyValueObservation?

        /// macOS calls this when the view appears in the window.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()

            // The window isn't complete yet at this moment. "async" waits until it is.
            DispatchQueue.main.async { [weak self] in self?.lockSidebar() }
        }

        private func lockSidebar() {
            // Views sit inside other views. Go up one step at a time until we reach the one that
            // splits the window in two. Its first part is the list.
            var view = superview
            while let current = view, !(current is NSSplitView) { view = current.superview }

            let split = (view as? NSSplitView)?.delegate as? NSSplitViewController
            guard let list = split?.splitViewItems.first else { return }

            // In AppKit, hiding the list is called collapsing it. SwiftUI allows that again every
            // now and then, so watch the setting and turn it off each time.
            list.isCollapsed = false
            observation = list.observe(\.canCollapse, options: .initial) { list, _ in
                if list.canCollapse { list.canCollapse = false }
            }
        }
    }
}

// Only for Xcode: shows this view while you edit it, without running the app.
#Preview {
    ContentView()
        .environmentObject(AppModel())
}
