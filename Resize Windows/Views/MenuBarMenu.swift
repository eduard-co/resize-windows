import AppKit
import SwiftUI

/// What a click on the menu bar icon shows.
struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Resize Windows") {
            // Without a Dock icon the app can't fully come to the front, so bring that back first.
            NSApp.setActivationPolicy(.regular)
            NSApp.unhide(nil)
            openWindow(id: MyApp.mainWindowID)
            NSApp.contentWindow?.deminiaturize(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Quit Resize Windows") { NSApp.terminate(nil) }
    }
}
