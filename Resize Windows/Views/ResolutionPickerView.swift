// The right side of the window: everything you see after picking a window from the list.
//
// How to read this file:
// - A "view" is one piece of the screen, such as a text, a button or a whole page.
// - Big views are built by putting smaller views inside each other, like nested boxes.
// - "VStack" stacks things from top to bottom. "HStack" puts them side by side.
// - The lines that start with a dot, such as ".padding(12)", change the view above them.

// SwiftUI is Apple's toolkit for drawing windows, buttons and text.
import SwiftUI

/// The whole right side: the preview, the current size, the custom size and the list of sizes.
struct ResolutionPickerView: View {
    /// The app's shared memory: which windows are open, which one is selected, and so on.
    @EnvironmentObject private var model: AppModel

    /// The window the person picked. This view shows sizes for it.
    let window: WindowInfo

    /// The size under the pointer, shown in the preview.
    /// "@State" is a note this view keeps for itself. When the note changes, the view redraws.
    /// The "?" means it can be empty, which it is when the pointer isn't over a size.
    @State private var hovered: Resolution?

    /// The same for people who use the keyboard.
    @FocusState private var focused: Resolution?

    /// "body" is what this view looks like. Every view has one.
    var body: some View {
        // Nothing here scrolls, so that every size is always visible. ContentView.swift makes sure
        // the window never gets too small for that. The "onChange" at the end forgets which size
        // the pointer was over when another window is picked.
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 24) {
                    // The little picture of the screen.
                    DisplayPreview(
                        display: window.display ?? .main,
                        window: window.frame,
                        target: target,
                        isFullScreen: window.isFullScreen
                    )
                    .frame(width: 300, height: 195)

                    // The text and the custom size, to the right of the picture.
                    details
                }

                // The columns of sizes, below the picture.
                sizes
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            // Empty space that pushes the last line to the bottom.
            Spacer(minLength: 12)

            footer
        }
        .onChange(of: window.id) { hovered = nil }
    }

    /// The current size in big text, and under it either the custom size or an explanation of why
    /// this window can't be resized.
    private var details: some View {
        VStack(alignment: .leading, spacing: 18) {
            // VoiceOver, which reads the screen aloud, reads these two texts as one. That is what
            // "accessibilityElement" does.
            VStack(alignment: .leading, spacing: 2) {
                Text(window.isFullScreen ? "Current state" : "Current size")
                    .foregroundStyle(.secondary)

                Group {
                    if window.isFullScreen {
                        Text("Full screen")
                    } else {
                        Text(Resolution(window.size).label).monospacedDigit()
                    }
                }
                .font(.system(size: 28, weight: .semibold))
                .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            // A "blocker" is a reason why the window can't be resized. Most windows have none.
            if let blocker = window.resizeBlocker {
                ResizeBlockerView(blocker: blocker)
            } else {
                CustomResolutionView(window: window, hovered: $hovered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The columns: 4:3, 16:9 and 16:10, and the person's own sizes if they added any. The settings
    /// decide which sizes are in them.
    private var sizes: some View {
        // The lines after the closing brace make the columns as tall as the longest one, instead of
        // filling the window. If the window can't be resized, they also turn the buttons off and
        // make them look faded.
        HStack(alignment: .top, spacing: 10) {
            // "ForEach" repeats what is inside it, here once for every column.
            ForEach(model.sizes.groups) { group in
                VStack(alignment: .leading, spacing: 0) {
                    // The top of the column: a small picture and its name.
                    SizeGroupTitle(group: group)
                        .padding(.horizontal, 8)
                        .frame(height: 30)

                    // One button for every size in the column.
                    ForEach(model.sizes.sizes(in: group)) { sizeButton($0) }
                }
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    .primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .disabled(window.resizeBlocker != nil)
        .opacity(window.resizeBlocker == nil ? 1 : 0.5)
    }

    /// Makes one button, such as "1280 × 720". A "func" is a recipe: give it a size, get a button.
    private func sizeButton(_ resolution: Resolution) -> some View {
        let isCurrent = !window.isFullScreen && Resolution(window.size) == resolution
        let isTooBig = window.isLargerThanScreen(resolution)

        // The first part of a button is what happens on a click. The second part is how it looks.
        // After that:
        // - "onHover" runs when the pointer moves onto the button and again when it leaves.
        // - "help" is the small tip that appears when the pointer rests on the button.
        // - The three "accessibility" lines tell VoiceOver what to say.
        return Button {
            // Not disabled instead, because that would dim it like a size that can't be used.
            if !isCurrent { Task { await model.resizeSelectedWindow(to: resolution) } }
        } label: {
            HStack {
                Text(resolution.label)
                    .monospacedDigit()
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .foregroundStyle(isTooBig ? .secondary : .primary)

                Spacer(minLength: 4)

                // At the end of the line: a checkmark for the current size, arrows for a size that
                // is too big.
                if isCurrent {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.accentColor)
                } else if isTooBig {
                    TooBigSymbol()
                }
            }
        }
        .buttonStyle(SizeButtonStyle(isHighlighted: previewed == resolution && !isCurrent))
        .focused($focused, equals: resolution)
        .onHover { isInside in
            if isInside { hovered = resolution } else if hovered == resolution { hovered = nil }
        }
        .help(
            isTooBig
                ? String(localized: "macOS or the app may limit the window to the size of the screen")
                : "")
        .accessibilityLabel(resolution.label)
        .accessibilityValue(window.note(for: resolution) ?? "")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    /// The size to show in the picture. "??" means: use the first one, or the second if that is
    /// empty.
    private var previewed: Resolution? { hovered ?? focused }

    /// Works out where the window would end up. A "CGRect" is a rectangle: a position and a size.
    /// "nil" means nothing, so in that case the picture shows only the window as it is now.
    private var target: CGRect? {
        guard let previewed else { return nil }
        return window.frame(resizedTo: previewed, centered: model.centersWindows)
    }

    /// The bottom line: what just happened, or a hint, and what the arrows mean.
    private var footer: some View {
        // Always tall enough for two lines of text, so that a long message doesn't move anything.
        HStack(spacing: 16) {
            if let status = model.status {
                StatusView(status: status).lineLimit(2)
            } else if window.resizeBlocker == nil {
                Text("Click a size to resize the window").foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                TooBigSymbol()
                Text("Larger than this display").foregroundStyle(.secondary)
            }
            .fixedSize()
        }
        .font(.callout)
        .frame(height: 32)
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }
}

/// The selected window's icon and name at the very top. When no window is selected its place stays
/// empty, because the top of our own window would get smaller without it.
struct TitleToolbar: ToolbarContent {
    /// The selected window, if there is one.
    let window: WindowInfo?

    /// What goes into the bar at the top.
    var body: some ToolbarContent {
        // It is a title, not a control, so it gets no glass behind it. Without the glass it also
        // loses its margin, so add one that lines the icon up with the picture below.
        ToolbarItem(placement: .navigation) {
            title.padding(.leading, 18)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    /// The window's icon and name, or an empty space of the same height.
    /// "@ViewBuilder" allows an "if" that shows one thing or another.
    @ViewBuilder private var title: some View {
        if let window {
            WindowTitle(window: window)
        } else {
            Color.clear.frame(width: 28, height: 28).accessibilityHidden(true)
        }
    }
}

/// The icon, title and app name at the top.
private struct WindowTitle: View {
    /// The window to name.
    let window: WindowInfo

    /// The icon on the left, and two lines of text beside it.
    var body: some View {
        HStack(spacing: 10) {
            AppIcon(processID: window.processID).frame(width: 28, height: 28)

            // Long titles stay on one line and get "…" in the middle.
            VStack(alignment: .leading, spacing: 0) {
                Text(window.displayTitle).font(.headline).truncationMode(.middle)
                Text(window.appName).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
        .frame(maxWidth: 420, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The top of a column: its picture and its name. The settings use it too.
struct SizeGroupTitle: View {
    /// Which column it is.
    let group: SizeGroup

    var body: some View {
        HStack(spacing: 7) {
            SizeGroupSymbol(group: group)
            Text(group.title).lineLimit(1)
        }
        .font(.headline)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The picture for a column: a rectangle in the right shape, or a star for the person's own sizes.
struct SizeGroupSymbol: View {
    /// Which column it is.
    let group: SizeGroup

    /// "switch" picks the line that matches the kind of column.
    var body: some View {
        switch group {
        case .ratio(let ratio):
            RatioSymbol(ratio: ratio)

        case .own:
            Image(systemName: "star")
                .imageScale(.small)
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)
        }
    }
}

/// An "extension" adds something new to code that already exists.
extension SizeGroup {
    /// The name people see. The shapes are called the same in every language.
    var title: String {
        switch self {
        case .ratio(let ratio): return ratio.rawValue
        case .own:
            return String(
                localized: "Yours", comment: "Short name of the column with the person's own sizes")
        }
    }
}

/// A small rectangle with the shape of 4:3, 16:9 or 16:10.
struct RatioSymbol: View {
    /// Which shape to draw.
    let ratio: AspectRatio

    /// Every rectangle is 16 wide. The shape decides how tall it is.
    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .strokeBorder(.secondary, lineWidth: 1.3)
            .frame(width: 16, height: 16 / ratio.value)
            .accessibilityHidden(true)
    }
}

/// An orange box that says why a window can't be resized.
struct ResizeBlockerView: View {
    /// The reason.
    let blocker: WindowError

    /// A warning sign with the text beside it. "fixedSize" gives the text as many lines as it
    /// needs, so that it is never cut off.
    var body: some View {
        Label {
            if blocker == .fullScreen {
                Text("Leave full screen first, then pick a size.")
            } else {
                Text(blocker.localizedDescription)
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .background(
            .orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The small arrows that mark a size as larger than the display.
private struct TooBigSymbol: View {
    /// The arrows are a picture that comes with macOS. We only pick its size and color.
    var body: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .imageScale(.small)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }
}

/// How a size button looks: plain, tinted under the pointer, and darker while it is clicked.
private struct SizeButtonStyle: ButtonStyle {
    /// True if the pointer is on the button, or if it was reached with the keyboard.
    let isHighlighted: Bool

    /// SwiftUI hands us the button's contents and tells us whether it is being clicked. We answer
    /// with how it should look.
    func makeBody(configuration: Configuration) -> some View {
        // How strong the color is, from 0 (invisible) to 1 (solid).
        let strength = configuration.isPressed ? 0.35 : isHighlighted ? 0.2 : 0

        // The accent color is the one chosen in System Settings. "contentShape" makes the whole
        // line clickable, not only the text.
        return configuration.label
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                Color.accentColor.opacity(strength),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// An "extension" adds something new to code that already exists. Here it is a small text that only
/// this file needs.
extension WindowInfo {
    /// The small note shown with a size: "Current size" if the window already has that size,
    /// "Larger than screen" if it wouldn't fit, or nothing at all (`nil` is Swift's word for
    /// "nothing").
    ///
    /// `String(localized:)` means "show this text in the user's language". The app looks the
    /// English text up in `Localizable.xcstrings`, which works like a dictionary, and uses the
    /// translation it finds there. If there is none, it shows the English.
    fileprivate func note(for resolution: Resolution) -> String? {
        if resolution == Resolution(size) { return String(localized: "Current size") }
        return isLargerThanScreen(resolution) ? String(localized: "Larger than screen") : nil
    }
}

/// The two boxes where you type your own width and height, and the button beside them.
private struct CustomResolutionView: View {
    /// The app's shared memory. We need it to ask for a resize.
    @EnvironmentObject private var model: AppModel

    /// The window that gets the typed size.
    let window: WindowInfo

    /// A "binding" is a note shared with the view around this one, so both can read and change it.
    @Binding var hovered: Resolution?

    /// The typed width and height. They are kept as text rather than numbers, so that the button
    /// notices every letter right away.
    /// "@AppStorage" saves them on the Mac, so they are still there the next time the app opens.
    @AppStorage("customWidth") private var width = ""
    @AppStorage("customHeight") private var height = ""

    /// The title, then the boxes and the button in one row, then a hint.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Custom size").foregroundStyle(.secondary)

            HStack(spacing: 8) {
                field("Width", text: $width)
                Text(verbatim: "×").fixedSize().foregroundStyle(.secondary).accessibilityHidden(true)
                field("Height", text: $height)

                Button("Resize", action: resize)
                    .disabled(!canResize)
                    .fixedSize()
                    .onHover { isInside in
                        if isInside { hovered = resolution } else { hovered = nil }
                    }
            }

            // Always takes up a line, so that the sizes below don't move while the user types.
            Text(hint.isEmpty ? " " : hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(hint.isEmpty)
        }
    }

    /// The typed text as a size, or nothing if it isn't one.
    private var resolution: Resolution? { Resolution(width: width, height: height) }

    /// "Bool" is a yes or no. This one decides whether the Resize button can be clicked.
    private var canResize: Bool {
        guard let resolution else { return false }
        return !model.isResizing && resolution != Resolution(window.size)
    }

    /// The small text under the boxes that says what is wrong or special about the typed size.
    private var hint: String {
        guard let resolution else {
            let isIncomplete = width.isEmpty || height.isEmpty
            let allowed = Resolution.allowed

            return isIncomplete
                ? ""
                : String(localized: """
                    Use whole numbers from \(String(allowed.lowerBound)) to \(String(allowed.upperBound))
                    """)
        }

        return window.note(for: resolution) ?? ""
    }

    /// Makes one of the two boxes. Pressing Return in it does the same as the button.
    private func field(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.roundedBorder)
            .monospacedDigit()
            .frame(width: 64)
            .onSubmit(resize)
    }

    /// Asks the app to resize the window. "guard" stops here if something isn't right.
    /// "Task" and "await" let the app keep working while the other app changes its window.
    private func resize() {
        guard canResize, let resolution else { return }
        Task { await model.resizeSelectedWindow(to: resolution) }
    }
}

/// Says how the last resize went, with a green, orange or red symbol.
struct StatusView: View {
    /// How it went, with the text to show.
    let status: AppModel.Status

    /// "switch" picks the line that matches how it went. Each one has its own symbol and color.
    var body: some View {
        switch status {
        case .success(let text): label(text, symbol: "checkmark.circle.fill", color: .green)
        case .warning(let text): label(text, symbol: "exclamationmark.circle.fill", color: .orange)
        case .failure(let text): label(text, symbol: "xmark.octagon.fill", color: .red)
        }
    }

    /// Only the symbol is colored, because colored text this small is hard to read.
    private func label(_ text: String, symbol: String, color: Color) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }
}
