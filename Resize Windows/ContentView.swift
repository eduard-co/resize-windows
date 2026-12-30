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

    /// What the window shows. "Group" treats what is inside it as one thing, so that the two
    /// ".frame" lines at the end set the size of both screens.
    var body: some View {
        Group {
            // macOS only lets this app resize windows after the person allows it.
            if model.hasPermission {
                // A window in two parts: a list on the left, and details about the selected item on
                // the right. "constant" means that the list can't be hidden. After the closing
                // brace:
                // - "overlay" puts an invisible strip on top of the line between the two parts.
                //   Dragging it makes the list wider, and the whole window with it.
                // - "task" keeps looking for new and closed windows for as long as this is on screen.
                NavigationSplitView(columnVisibility: .constant(.all)) {
                    WindowListView()
                        .alwaysVisibleSidebar()
                        .navigationSplitViewColumnWidth(currentListWidth)
                } detail: {
                    // With an exact width, macOS knows how many lines each text needs.
                    details
                        .frame(width: Self.detailsWidth)
                        .frame(maxHeight: .infinity)
                        .toolbar { TitleToolbar(window: model.selectedWindow) }
                }
                .overlay(alignment: .leading) {
                    // More of the strip is on the right of the line than on the left, because the
                    // list's scroll bar is on the left.
                    ListWidthHandle(width: $listWidth, allowed: Self.listWidths)
                        .frame(width: 9)
                        .offset(x: currentListWidth - 3)
                }
                .task {
                    await model.watchWindows {
                        // Is our window open and not completely covered?
                        // Not `NSApp.occlusionState`, which also counts the menu bar icon.
                        NSApp.contentWindow?.occlusionState.contains(.visible) ?? false
                    }
                }
            } else {
                // Not allowed yet: explain what to do, and keep checking until it is.
                PermissionView()
                    .task { await model.waitForPermission() }
            }
        }
        .frame(width: currentListWidth + Self.detailsWidth)
        .frame(minHeight: Self.minimumHeight, maxHeight: .infinity)
    }

    /// How wide the right side is. This never changes. It leaves enough room for the text in every
    /// language, so check it when you add one.
    private static let detailsWidth: Double = 676

    /// How wide the list on the left can be. The text under the list has to fit in every language,
    /// also at the narrowest.
    private static let listWidths = 240.0...400.0

    /// How wide the list is now. "@AppStorage" saves it on the Mac, so it is still the same the next
    /// time the app opens.
    @AppStorage("listWidth") private var listWidth = 264.0

    /// The saved width could be one that isn't allowed, for example from another version of the app.
    /// So everything on the screen uses this one, which is always allowed.
    private var currentListWidth: Double { listWidth.limited(to: Self.listWidths) }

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
    /// The picture. If nobody gives us another one, it shows an empty screen.
    var preview = DisplayPreview()

    /// The two texts. "LocalizedStringKey" means that they are shown in the language of the
    /// person's Mac.
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    /// The picture, the title and the message, from top to bottom.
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

/// An "extension" adds something new to code that already exists, here to every view.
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
    /// SwiftUI asks for the view once, and then shows it.
    func makeNSView(context: Context) -> NSView { LockView() }

    /// SwiftUI calls this when something changed. Nothing in this view can change, so it is empty.
    func updateNSView(_ view: NSView, context: Context) {}

    /// The invisible view itself, made with AppKit.
    private final class LockView: NSView {
        /// Keeps watching the setting for as long as this view exists.
        private var observation: NSKeyValueObservation?

        /// macOS calls this when the view appears in the window.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()

            // The window isn't complete yet at this moment. "async" waits until it is.
            DispatchQueue.main.async { [weak self] in self?.lockSidebar() }
        }

        /// Finds the list on the left and makes sure that it can't be hidden.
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
