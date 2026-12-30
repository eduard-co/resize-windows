import AppKit
import SwiftUI

struct PermissionView: View {
    private static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    var body: some View {
        VStack(spacing: 20) {
            PlaceholderView(
                symbol: "lock.shield",
                title: "Allow Accessibility access",
                message: """
                    macOS requires it before an app can see and resize other apps' windows. \
                    Turn on Resize Windows under Privacy & Security, Accessibility.
                    """
            )
            Button("Open System Settings") {
                // Adds the app to the list, so there is a switch to turn on.
                AccessibilityPermission.request()
                NSWorkspace.shared.open(Self.settingsURL)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
