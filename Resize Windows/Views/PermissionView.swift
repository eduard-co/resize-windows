// This file is the first screen a new user sees. macOS doesn't let an app touch other apps'
// windows until the person allows it, so this screen explains that and offers a button that opens
// the right page in System Settings. Once the app is allowed, ContentView.swift shows the list of
// windows instead.

import AppKit
import SwiftUI

/// The screen that asks for permission.
/// A "View" is SwiftUI's word for anything that can be shown on the screen.
struct PermissionView: View {
    /// The address of the right page in System Settings. It works like a web link, but it opens a
    /// page of settings. The "!" at the end means: we are sure that this is a valid address.
    private static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    /// Opens that page. "static" lets the menu bar pop-up use this too, without this screen.
    static func openSettings() {
        // Adds the app to the list, so there is a switch to turn on.
        AccessibilityPermission.request()

        // Then open the page with that list.
        NSWorkspace.shared.open(settingsURL)
    }

    /// What is on the screen.
    var body: some View {
        // A "VStack" puts things below each other. Here: the explanation, then the button.
        VStack(spacing: 20) {
            // A picture with a title and a text. It is defined in ContentView.swift.
            PlaceholderView(
                preview: .example,
                title: "Allow Accessibility access",
                message: """
                    macOS requires it before an app can see and resize other apps' windows. \
                    Turn on Resize Windows under Privacy & Security, Accessibility.
                    """
            )

            // The text is what people see. The code between { and } runs when they click it.
            Button("Open System Settings") { Self.openSettings() }

            // Make the button big and colorful, because it is the one thing to do here.
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }

        // Leave some room around it, and let it fill the whole window, so that it sits in the
        // middle.
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
