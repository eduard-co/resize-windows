import AppKit
import SwiftUI

struct WindowListView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List(model.windows, selection: $model.selection) { window in
            WindowRow(window: window)
        }
        .overlay {
            if model.hasScanned && model.windows.isEmpty {
                PlaceholderView(
                    symbol: "macwindow.badge.plus",
                    title: "No open windows",
                    message: "Open a window in another app and it will show up here."
                )
                .padding()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                Toggle("Center windows when resizing", isOn: $model.centersWindows)
                    .toggleStyle(.checkbox)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(.bar)
        }
    }
}

private struct WindowRow: View {
    let window: WindowInfo

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(processID: window.processID)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(window.displayTitle)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
        .help(window.displayTitle)
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        var parts = [window.appName, Resolution(window.size).label]
        if window.isFullScreen { parts.append(String(localized: "Full screen")) }
        if window.isMinimized { parts.append(String(localized: "Minimized")) }
        return parts.joined(separator: " · ")
    }
}

struct AppIcon: View {
    let processID: pid_t

    var body: some View {
        if let icon = NSRunningApplication(processIdentifier: processID)?.icon {
            Image(nsImage: icon).resizable().accessibilityHidden(true)
        } else {
            Image(systemName: "macwindow").accessibilityHidden(true)
        }
    }
}
