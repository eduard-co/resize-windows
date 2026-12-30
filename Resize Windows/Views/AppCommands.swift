import SwiftUI

/// The app's own menus at the top of the screen.
struct AppCommands: Commands {
    @ObservedObject var model: AppModel

    var body: some Commands {
        SidebarCommands()
        CommandMenu(Self.resizeMenuName) { ResizeMenu(model: model) }
        CommandGroup(replacing: .help) {
            Link("Resize Windows Documentation", destination: Self.repository("#readme"))
            Link("Report a Problem", destination: Self.repository("/issues/new"))
        }
    }

    /// The name of the Resize menu at the top of the screen.
    ///
    /// In English, "Resize" can name a menu or tell the app to do something. Other languages use
    /// two different words: in Romanian the menu is "Redimensionare" and the button
    /// "Redimensionează". So the menu gets its own label in the translation file, `resizeMenuName`,
    /// instead of sharing the button's. `defaultValue` is the English text, and `comment` is a hint
    /// for translators.
    private static var resizeMenuName: String {
        String(localized: "resizeMenuName", defaultValue: "Resize", comment: "Name of a menu, a noun")
    }

    private static func repository(_ suffix: String) -> URL {
        URL(string: "https://github.com/eduard-co/resize-windows" + suffix)!
    }
}

/// Resizes the window selected in the list.
private struct ResizeMenu: View {
    @ObservedObject var model: AppModel

    @AppStorage("customWidth") private var customWidth = ""
    @AppStorage("customHeight") private var customHeight = ""

    var body: some View {
        Text(selectionTitle)
        Divider()
        ForEach(AspectRatio.allCases) { ratio in
            Menu(ratio.rawValue) {
                ForEach(ratio.resolutions) { sizeItem($0) }
            }
        }
        if let custom = Resolution(width: customWidth, height: customHeight) {
            sizeItem(custom, isCustom: true)
        }
        Divider()
        Toggle("Center Windows When Resizing", isOn: $model.centersWindows)
    }

    private var selectionTitle: String {
        guard let window = model.selectedWindow else {
            return String(localized: "Select a window in the list first")
        }
        let title = window.displayTitle
        return "\(window.appName): \(title.count > 40 ? title.prefix(40) + "…" : title)"
    }

    private var canResize: Bool {
        guard model.hasPermission, !model.isResizing, let window = model.selectedWindow else {
            return false
        }
        return window.resizeBlocker == nil
    }

    /// A toggle, because that is how a menu item gets a checkmark.
    private func sizeItem(_ resolution: Resolution, isCustom: Bool = false) -> some View {
        let window = model.selectedWindow
        let isCurrent = window.map { Resolution($0.size) == resolution } ?? false
        let isTooBig = window?.isLargerThanScreen(resolution) ?? false
        let isOn = Binding(
            get: { isCurrent },
            set: { _ in
                if !isCurrent { Task { await model.resizeSelectedWindow(to: resolution) } }
            })
        var label = resolution.label
        if isCustom { label = String(localized: "Custom: \(label)") }
        if isTooBig { label = String(localized: "\(label) (larger than screen)") }
        return Toggle(label, isOn: isOn)
            .disabled(!canResize)
    }
}
