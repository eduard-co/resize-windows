import SwiftUI

struct ResolutionPickerView: View {
    @EnvironmentObject private var model: AppModel
    let window: WindowInfo

    private let columns = [GridItem(.adaptive(minimum: 130), spacing: 10)]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if let blocker {
                        Label(blocker, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    }
                    CustomResolutionView(window: window, isBlocked: blocker != nil)
                    ForEach(AspectRatio.allCases) { ratio in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(ratio.rawValue).font(.headline)
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                                ForEach(ratio.resolutions) { resolutionButton($0) }
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let status = model.status {
                Divider()
                StatusView(status: status)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            AppIcon(processID: window.processID)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(window.displayTitle)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Text("\(window.appName) · currently \(Resolution(window.size).label)")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var blocker: String? { window.resizeBlocker?.errorDescription }

    private func resolutionButton(_ resolution: Resolution) -> some View {
        let isCurrent = Resolution(window.size) == resolution
        return Button {
            Task { await model.resizeSelectedWindow(to: resolution) }
        } label: {
            VStack(spacing: 2) {
                Text(resolution.label).monospacedDigit()
                Text(window.note(for: resolution) ?? " ")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .disabled(blocker != nil || isCurrent || model.isResizing)
        .help(
            window.isLargerThanScreen(resolution)
                ? String(localized: "macOS or the app may limit the window to the size of the screen")
                : "")
    }
}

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

private struct CustomResolutionView: View {
    @EnvironmentObject private var model: AppModel
    let window: WindowInfo
    let isBlocked: Bool

    // Text rather than numbers, so that the button sees what is typed before the field commits it.
    @AppStorage("customWidth") private var width = ""
    @AppStorage("customHeight") private var height = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Custom").font(.headline)
            HStack(spacing: 8) {
                field("Width", text: $width)
                Text(verbatim: "×").foregroundStyle(.secondary).accessibilityHidden(true)
                field("Height", text: $height)
                Button("Resize", action: resize).disabled(!canResize)
            }
            // Always takes up a line, so that the sizes below don't move while the user types.
            Text(hint.isEmpty ? " " : hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(hint.isEmpty)
        }
    }

    private var resolution: Resolution? { Resolution(width: width, height: height) }

    private var canResize: Bool {
        guard let resolution else { return false }
        return !isBlocked && !model.isResizing && resolution != Resolution(window.size)
    }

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

    private func field(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.roundedBorder)
            .monospacedDigit()
            .frame(width: 80)
            .onSubmit(resize)
    }

    private func resize() {
        guard canResize, let resolution else { return }
        Task { await model.resizeSelectedWindow(to: resolution) }
    }
}

struct StatusView: View {
    let status: AppModel.Status

    var body: some View {
        switch status {
        case .success(let text):
            Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .warning(let text):
            Label(text, systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
        case .failure(let text):
            Label(text, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
        }
    }
}
