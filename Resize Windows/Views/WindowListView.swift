// The left side of the window: the list of open windows, and the checkboxes under it. Picking a
// window here decides what the right side shows.

// AppKit is Apple's older toolkit for Mac apps. SwiftUI is the newer one, which draws the views.
import AppKit
import SwiftUI

/// The list of open windows. Clicking one selects it.
struct WindowListView: View {
    /// The app's shared memory. It holds the list of windows and remembers which one is selected.
    @EnvironmentObject private var model: AppModel

    /// The selected row. The list changes this while SwiftUI is busy redrawing, and changing the
    /// shared memory at that moment isn't allowed. So the list gets its own copy, and the two
    /// "onChange" lines below keep both the same.
    @State private var selection: WindowInfo.ID?

    /// What appears when the pointer rests on the checkbox about displays. "LocalizedStringKey"
    /// means that it is shown in the language of the person's Mac. The backslash at the end of a
    /// line joins it with the next one.
    private static let layoutsHelp: LocalizedStringKey = """
        When you connect or disconnect a display, windows go back to the size and place they \
        last had.
        """

    /// The list, with the checkboxes at the bottom.
    var body: some View {
        // A standard Mac list. The "$" lets the list change the selection, not only read it.
        // "safeAreaInset" keeps the checkboxes at the bottom while the list scrolls above it.
        List(selection: $selection) {
            Section {
                // One row for every open window.
                ForEach(model.windows) { WindowRow(window: $0) }
            } header: {
                HStack {
                    Text("Open windows")
                    Spacer()

                    // How many windows there are.
                    if !model.windows.isEmpty {
                        Text(verbatim: String(model.windows.count)).monospacedDigit()
                    }
                }
                .padding(.trailing, 8)
            }
        }
        .listStyle(.sidebar)
        .onAppear { selection = model.selection }
        .onChange(of: selection) { model.selection = selection }
        .onChange(of: model.selection) { selection = model.selection }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Center windows when resizing", isOn: $model.centersWindows)
                        .toggleStyle(.checkbox)

                    Toggle("Remember windows per display", isOn: $model.remembersLayouts)
                        .toggleStyle(.checkbox)
                        .help(Self.layoutsHelp)

                    OpenAtLoginToggle()
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(.bar)
        }
    }
}

/// One row: the app's icon, the window's title, and a smaller line under it.
private struct WindowRow: View {
    /// The window this row is about.
    let window: WindowInfo

    /// From left to right: the icon, the two lines of text, and sometimes a symbol.
    var body: some View {
        // The ".help" at the end shows the full title when the pointer rests on the row, in case it
        // was cut short.
        HStack(spacing: 10) {
            AppIcon(processID: window.processID)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(window.displayTitle)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(window.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            // An empty space that pushes the symbol to the right edge.
            Spacer(minLength: 0)

            if let stateSymbol {
                Image(systemName: stateSymbol)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 3)
        .help(window.displayTitle)
        .accessibilityElement(children: .combine)
    }

    /// The name of a symbol for a window that is full screen or minimized. Other windows get none.
    private var stateSymbol: String? {
        if window.isFullScreen { return "rectangle.inset.filled" }
        return window.isMinimized ? "minus.rectangle" : nil
    }
}

/// An "extension" adds something new to code that already exists. The menu bar pop-up uses this
/// too.
extension WindowInfo {
    /// A short line about the window, such as "Safari · 1280 × 800". Read "a ? b : c" as "if a,
    /// then b, otherwise c".
    var summary: String {
        let state =
            isFullScreen
            ? String(localized: "Full screen")
            : isMinimized ? String(localized: "Minimized") : Resolution(size).label

        return "\(appName) · \(state)"
    }
}

/// An app's icon, or a plain window symbol if the app has none.
struct AppIcon: View {
    /// The number macOS gives every running app. We use it to ask for that app's icon.
    let processID: pid_t

    /// If macOS gives us an icon, show it. Otherwise show the plain symbol.
    var body: some View {
        if let icon = NSRunningApplication(processIdentifier: processID)?.icon {
            Image(nsImage: icon).resizable().accessibilityHidden(true)
        } else {
            Image(systemName: "macwindow").accessibilityHidden(true)
        }
    }
}
