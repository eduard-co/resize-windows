// Finds out whether the button in Safari is turned on, and opens the place where people can change
// that. Apple doesn't let an app turn it on by itself.

import Foundation
import SafariServices

/// The app's Safari extension, seen from the app.
///
/// An "enum" without choices is just a name to put some functions under.
enum SafariButton {
    /// The extension's name inside macOS: the app's own name with ".safari" behind it.
    private static let identifier = (Bundle.main.bundleIdentifier ?? "") + ".safari"

    /// Is the button turned on? The answer is nil, which means "we don't know", if Safari hasn't
    /// found the extension.
    ///
    /// "async" marks work that can take a moment, and "await" waits for it without freezing the app.
    static func isOn() async -> Bool? {
        try? await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: identifier)
            .isEnabled
    }

    /// Opens Safari with its settings for extensions.
    static func openSettings() async {
        do {
            try await SFSafariApplication.showPreferencesForExtension(withIdentifier: identifier)
        } catch {
            // Safari doesn't know the extension. Open Safari anyway, so that the click does
            // something.
            guard
                let safari = NSWorkspace.shared.urlForApplication(
                    withBundleIdentifier: "com.apple.Safari")
            else { return }

            _ = try? await NSWorkspace.shared.openApplication(
                at: safari, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
