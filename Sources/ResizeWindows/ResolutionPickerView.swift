import ResizeWindowsCore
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

    private var blocker: String? {
        if window.isFullScreen { return WindowError.fullScreen.errorDescription }
        if !window.isResizable { return WindowError.notResizable.errorDescription }
        return nil
    }

    private func resolutionButton(_ resolution: Resolution) -> some View {
        let isCurrent = Resolution(window.size) == resolution
        let isTooBig = window.availableSize.map { !resolution.fits(in: $0) } ?? false
        return Button {
            Task { await model.resizeSelectedWindow(to: resolution) }
        } label: {
            VStack(spacing: 2) {
                Text(resolution.label).monospacedDigit()
                Text(isCurrent ? "Current size" : isTooBig ? "Larger than screen" : " ")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .disabled(blocker != nil || isCurrent || model.isResizing)
        .help(isTooBig ? "macOS or the app may limit the window to the size of the screen" : "")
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
