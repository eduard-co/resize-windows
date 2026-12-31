// What you see when you click the icon in the menu bar.
//
// It has two pages. The first is the list of open windows. Clicking one slides in the second page,
// with a preview and the sizes for that window. MenuBarController.swift opens and closes it.

import AppKit
import SwiftUI

/// The numbers and animations of the pop-up, in one place. Sizes are in points, the unit macOS
/// uses.
nonisolated enum PopupStyle {
    /// How wide the pop-up is.
    static let width: CGFloat = 336

    /// The empty space around the pop-up inside its invisible window.
    static let margin: CGFloat = 40

    /// How tall the invisible window is. The pop-up itself is only as tall as it needs to be.
    static let windowHeight: CGFloat = 720

    /// The gap between the menu bar and the pop-up.
    static let topGap: CGFloat = 8

    /// How round the corners are.
    static let cornerRadius: CGFloat = 22

    /// A "spring" goes a little too far and then comes back. That is the small bounce.
    static let opening = Animation.spring(response: 0.37, dampingFraction: 0.72)

    /// Closing is quick and simple. The time is in seconds.
    static let closingTime = 0.14
    static let closing = Animation.easeIn(duration: closingTime)

    /// Sliding from the list to a window's page and back.
    static let changingPage = Animation.easeInOut(duration: 0.28)
}

/// The whole pop-up.
struct MenuBarPopup: View {
    /// Whether the pop-up is open, and which page it shows.
    @ObservedObject var state: PopupState

    /// Pieces of code from `MenuBarController`, to run when a button is clicked.
    let openApp: () -> Void
    let openSettings: () -> Void
    let close: () -> Void

    /// The app's shared memory, the same one the main window uses.
    @EnvironmentObject private var model: AppModel

    /// True for people who asked their Mac to avoid moving things around.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The pages with glass behind them, at the top of the invisible window.
    var body: some View {
        VStack(spacing: 0) {
            pages
                .frame(width: PopupStyle.width)

                // Cuts off the part of a page that is still sliding in or out.
                .clipShape(shape)
                .modifier(PopupBackground(shape: shape))

                // Closed means very small, with its top at the icon. Opening makes it full size, so
                // it seems to grow out of the icon.
                .scaleEffect(
                    state.isOpen || reduceMotion ? 1 : 0.12,
                    anchor: UnitPoint(x: state.iconPosition, y: 0))
                .opacity(state.isOpen ? 1 : 0)
            Spacer(minLength: 0)
        }
        .padding(.top, PopupStyle.topGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        // The invisible window is bigger than the pop-up. A click on that empty part closes it.
        .background(Color.clear.contentShape(Rectangle()).onTapGesture(perform: close))

        // Looks for new and closed windows, but only while the pop-up is open.
        .task(id: state.isOpen) {
            if state.isOpen { await model.watchWindows { true } }
        }
    }

    /// The outline of the pop-up: a rectangle with round corners.
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PopupStyle.cornerRadius, style: .continuous)
    }

    /// The list or the picked window. A "transition" is how a page comes and goes: the list moves
    /// to the left and the window's page to the right.
    private var pages: some View {
        ZStack(alignment: .top) {
            if state.showsWindow, model.hasPermission, let window = model.selectedWindow {
                WindowPage(window: window, openApp: openApp) { showWindow(false) }
                    .id(window.id)
                    .transition(slide(.trailing))
            } else {
                listPage.transition(slide(.leading))
            }
        }
    }

    /// How a page comes and goes. "edge" is the side it moves to.
    private func slide(_ edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    /// Switches between the list and the picked window's page.
    private func showWindow(_ show: Bool) {
        withAnimation(PopupStyle.changingPage) { state.showsWindow = show }
    }

    /// The first page: the list, or a message if there is nothing to list.
    private var listPage: some View {
        VStack(spacing: 10) {
            header

            if !model.hasPermission {
                PopupMessage(
                    color: .accentColor,
                    title: "Allow Accessibility access",
                    message: """
                        macOS requires it before an app can see and resize other apps' windows.
                        """
                ) {
                    Button("Open System Settings") {
                        close()
                        PermissionView.openSettings()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            } else if !model.hasScanned {
                // Still looking for windows, which is usually too quick to notice.
                ProgressView().controlSize(.small).frame(height: 120)
            } else if windows.isEmpty {
                PopupMessage(
                    color: .secondary,
                    title: "No open windows",
                    message: "Open a window in another app and it will show up here.")
            } else {
                PopupWindowList(windows: windows) { window in
                    // Remember which window was picked, then slide its page in.
                    model.selection = window.id
                    showWindow(true)
                }
            }

            PopupFooter(openApp: openApp)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    /// The line at the top: the title with the number of windows, and the gear for the settings.
    /// Without a list, only the gear is there.
    private var header: some View {
        HStack(spacing: 8) {
            if showsList {
                HStack {
                    Text("Open windows").accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text(verbatim: String(windows.count)).monospacedDigit()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            } else {
                Spacer()
            }

            Button(action: openSettings) {
                Image(systemName: "gearshape")
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings…")
            .help("Settings…")
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.bottom, -10)
    }

    /// Is there a list of windows to show?
    private var showsList: Bool {
        model.hasPermission && model.hasScanned && !windows.isEmpty
    }

    /// Minimized windows are left out, because you can't see them change.
    private var windows: [WindowInfo] { model.windows.filter { !$0.isMinimized } }
}

/// The glass behind the pop-up. A "modifier" is a set of changes that can be put on any view.
private struct PopupBackground: ViewModifier {
    /// The outline to fill with glass.
    let shape: RoundedRectangle

    /// Gets the view and gives it back with the glass behind it.
    func body(content: Content) -> some View {
        // Apple's own Liquid Glass, with its own edge and shadow.
        content.glassEffect(.regular, in: shape)
    }
}

/// The colored shape behind the row or the size under the pointer. The text on it is white.
private struct PopupHighlight: View {
    /// How round its corners are.
    let cornerRadius: CGFloat

    /// The accent color with a thin layer of black over it. The black makes white text readable on
    /// every accent color, even yellow.
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        shape.fill(Color.strongAccent).overlay(shape.fill(.black.opacity(0.35)))
    }
}

/// The list of open windows.
private struct PopupWindowList: View {
    /// The windows to list.
    let windows: [WindowInfo]

    /// A piece of code to run when one of them is clicked. It is told which one.
    let pick: (WindowInfo) -> Void

    /// How tall one row is.
    private static let rowHeight: CGFloat = 46

    /// With more windows than this, the list scrolls.
    private static let visibleRows = 9

    /// The rows below each other.
    var body: some View {
        // A scrolling list takes all the room it gets, so tell it exactly how tall to be.
        ScrollView {
            VStack(spacing: 0) {
                ForEach(windows) { window in
                    PopupWindowRow(window: window) { pick(window) }
                        .frame(height: Self.rowHeight)
                }
            }
        }
        .frame(height: Self.rowHeight * CGFloat(min(windows.count, Self.visibleRows)))
        .padding(.horizontal, 8)
    }
}

/// One window in the list. It is a button that lights up under the pointer.
private struct PopupWindowRow: View {
    /// The window this row is about.
    let window: WindowInfo

    /// A piece of code to run when the row is clicked.
    let action: () -> Void

    /// True while the pointer is on this row.
    @State private var isHovered = false

    /// The app's icon, the window's title with a smaller line under it, and an arrow.
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                AppIcon(processID: window.processID).frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(window.displayTitle).fontWeight(.medium).truncationMode(.middle)
                    Text(window.summary)
                        .font(.caption)
                        .foregroundStyle(isHovered ? .white : .secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Group {
                    if window.isFullScreen { Image(systemName: "rectangle.inset.filled") }
                    Image(systemName: "chevron.forward").fontWeight(.semibold).imageScale(.small)
                }
                .foregroundStyle(isHovered ? .white : .secondary)
                .accessibilityHidden(true)
            }
            .foregroundStyle(isHovered ? .white : .primary)
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
            .background { if isHovered { PopupHighlight(cornerRadius: 10) } }

            // Makes the whole row clickable, not only the text.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(window.displayTitle)
    }
}

/// The second page: the preview and the sizes for one window.
private struct WindowPage: View {
    /// The window to resize.
    let window: WindowInfo

    /// Pieces of code to run for "Open Resize Windows" and for the arrow back to the list.
    let openApp: () -> Void
    let goBack: () -> Void

    /// The app's shared memory. We need it to ask for a resize.
    @EnvironmentObject private var model: AppModel

    /// The size under the pointer, shown in the preview.
    @State private var hovered: Resolution?

    /// The group of sizes the person picked. It is empty at first, and then the best one is used.
    @State private var pickedGroup: SizeGroup?

    /// The groups to choose from: 4:3, 16:9, 16:10 and the person's own sizes. A group without any
    /// size that fits on the window's screen is left out.
    private var groups: [SizeGroup] {
        model.sizes.groups.filter { !fittingSizes(in: $0).isEmpty }
    }

    /// The sizes in a group that fit on the window's screen.
    private func fittingSizes(in group: SizeGroup) -> [Resolution] {
        model.sizes.sizes(in: group).filter { !window.isLargerThanScreen($0) }
    }

    /// The group to show, or nil if there are none.
    private var group: SizeGroup? {
        // What the person picked comes first, unless it has disappeared in the meantime.
        if let pickedGroup, groups.contains(pickedGroup) { return pickedGroup }

        // If the window has one of the person's own sizes, start there.
        let current = Resolution(window.size)
        if groups.contains(.own), model.sizes.own.contains(current) { return .own }

        // Otherwise take the shape that looks most like the window.
        let ratios = AspectRatio.allCases.filter { groups.contains(.ratio($0)) }
        return AspectRatio.closest(to: current, in: ratios).map(SizeGroup.ratio) ?? groups.first
    }

    /// From top to bottom: the name, the preview, the sizes, and the line with the buttons. If the
    /// window can't be resized, the reason takes the place of the sizes.
    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                header
                DisplayPreview(
                    display: window.display ?? .main,
                    window: window.frame,
                    target: hovered.flatMap {
                        window.frame(resizedTo: $0, centered: model.centersWindows)
                    },
                    isFullScreen: window.isFullScreen)

                if let blocker = window.resizeBlocker {
                    ResizeBlockerView(blocker: blocker)
                } else if let group {
                    groupPicker(picked: group)
                    sizes(in: group)
                    problem
                } else {
                    Text("None of your sizes fit on this display.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                }
            }
            .padding(.horizontal, 12)

            PopupFooter(openApp: openApp)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    /// The arrow back to the list, and which window this is.
    private var header: some View {
        HStack(spacing: 10) {
            Button(action: goBack) {
                Image(systemName: "chevron.backward")
                    .fontWeight(.semibold)
                    .frame(width: 28, height: 28)
                    .background(.primary.opacity(0.07), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            .help("Back")

            AppIcon(processID: window.processID).frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(window.displayTitle).fontWeight(.semibold).truncationMode(.middle)
                Text(window.summary).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
        .frame(height: 44)
    }

    /// The groups side by side. A click picks one.
    private func groupPicker(picked: SizeGroup) -> some View {
        HStack(spacing: 0) {
            ForEach(groups) { option in
                let isPicked = option == picked

                Button {
                    // The number of sizes can change, so the pop-up may grow or shrink a little.
                    withAnimation(PopupStyle.changingPage) { pickedGroup = option }
                } label: {
                    HStack(spacing: 5) {
                        SizeGroupSymbol(group: option)

                        // In some languages the name of the own sizes is long. Then make it smaller.
                        Text(option.title)
                            .fontWeight(isPicked ? .semibold : .medium)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .font(.callout)
                    .foregroundStyle(isPicked ? .primary : .secondary)
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .background(.primary.opacity(isPicked ? 0.12 : 0), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.06), in: Capsule())
    }

    /// The sizes in that group that fit on the window's screen, two on each line.
    private func sizes(in group: SizeGroup) -> some View {
        // Two columns that share the width equally.
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible())]

        // "Lazy" is only part of the name. It is a grid that fills one line after another.
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(fittingSizes(in: group)) { sizeButton($0) }
        }
    }

    /// Makes the button for one size. Clicking it resizes the window right away.
    private func sizeButton(_ resolution: Resolution) -> some View {
        let isCurrent = Resolution(window.size) == resolution
        let isHighlighted = hovered == resolution && !isCurrent

        return Button {
            // Clicking the size it already has does nothing.
            if !isCurrent { Task { await model.resizeSelectedWindow(to: resolution) } }
        } label: {
            HStack(spacing: 5) {
                Text(resolution.label)
                    .monospacedDigit()
                    .fontWeight(isCurrent ? .semibold : .medium)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .foregroundStyle(isHighlighted ? .white : .primary)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background {
                if isHighlighted {
                    PopupHighlight(cornerRadius: 11)
                } else {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(.primary.opacity(0.06))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isInside in
            if isInside { hovered = resolution } else if hovered == resolution { hovered = nil }
        }
        .accessibilityLabel(resolution.label)
        .accessibilityValue(isCurrent ? String(localized: "Current size") : "")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    /// Says so if the window didn't take the size. When it did, the checkmark is enough.
    @ViewBuilder private var problem: some View {
        switch model.status {
        case .warning, .failure:
            if let status = model.status {
                StatusView(status: status)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .success, nil:
            EmptyView()
        }
    }
}

/// A symbol, a title and an explanation, for when there is no list to show. `Actions` is whatever
/// goes under them, such as a button.
private struct PopupMessage<Actions: View>: View {
    /// The color of the symbol.
    let color: Color

    /// The two texts, shown in the language of the person's Mac.
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    /// What goes under them.
    @ViewBuilder var actions: Actions

    /// Everything below each other, in the middle.
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "macwindow")
                .font(.system(size: 32))
                .foregroundStyle(color)
                .padding(.bottom, 6)
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold))
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 8)
            actions
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 270)
        .padding(.vertical, 18)
    }
}

/// A shorter way to make that message, for when nothing goes under it.
extension PopupMessage where Actions == EmptyView {
    /// The same message without a button.
    fileprivate init(color: Color, title: LocalizedStringKey, message: LocalizedStringKey) {
        self.init(color: color, title: title, message: message) { EmptyView() }
    }
}

/// The line at the bottom of both pages: open the app, or quit it.
private struct PopupFooter: View {
    /// A piece of code to run for "Open Resize Windows".
    let openApp: () -> Void

    /// A thin line, and the two buttons under it. "terminate" is macOS's word for quitting.
    var body: some View {
        VStack(spacing: 10) {
            Divider()
            HStack {
                button(action: openApp) {
                    Image(systemName: "arrow.up.forward.app").accessibilityHidden(true)
                    Text("Open Resize Windows")
                }

                Spacer(minLength: 8)

                button { NSApp.terminate(nil) } label: { Text("Quit") }
                    .accessibilityLabel("Quit Resize Windows")
                    .help("Quit Resize Windows")
            }
        }
        .padding(.horizontal, 12)
    }

    /// Both buttons look the same, so this is the one recipe for them.
    private func button<Label: View>(
        action: @escaping () -> Void, @ViewBuilder label: () -> Label
    ) -> some View {
        let label = label()

        return Button(action: action) {
            HStack(spacing: 6) { label }
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(.primary.opacity(0.07), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
