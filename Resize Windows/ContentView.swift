import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if model.hasPermission {
            NavigationSplitView {
                WindowListView()
                    .navigationSplitViewColumnWidth(min: 240, ideal: 300)
            } detail: {
                if let window = model.selectedWindow {
                    ResolutionPickerView(window: window)
                } else {
                    VStack(spacing: 12) {
                        PlaceholderView(
                            symbol: "macwindow",
                            title: "No window selected",
                            message: "Pick a window from the list to see the sizes you can give it."
                        )
                        if let status = model.status { StatusView(status: status) }
                    }
                    .padding()
                }
            }
            .task { await model.refresh() }
            .onReceive(
                NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            ) { _ in
                Task { await model.refresh() }
            }
        } else {
            PermissionView()
                .task { await model.waitForPermission() }
        }
    }
}

struct PlaceholderView: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold))
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppModel())
}
