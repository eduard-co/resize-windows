// This file is the little menu that opens when you click the app's icon at the top right of the
// screen, near the clock. It has two items: one opens the app's window, the other quits the app.

import AppKit
import SwiftUI

/// What a click on the menu bar icon shows.
/// A "View" is SwiftUI's word for anything that can be shown on the screen.
struct MenuBarMenu: View {
    /// A tool that SwiftUI lends us for opening one of the app's windows.
    @Environment(\.openWindow) private var openWindow

    /// The items in the menu, from top to bottom.
    var body: some View {
        // The text is what people see. The code between { and } runs when they click it.
        Button("Open Resize Windows") {
            // Without a Dock icon the app can't fully come to the front, so bring that back first.
            NSApp.setActivationPolicy(.regular)

            // If the whole app was hidden, show it again. "nil" means "nothing": macOS allows us
            // to say who is asking, and we have nothing to say there.
            NSApp.unhide(nil)

            // Open the main window, or go to it if it is already open.
            openWindow(id: MyApp.mainWindowID)

            // If the window was shrunk into the Dock, bring it back out.
            NSApp.contentWindow?.deminiaturize(nil)

            // Finally, put the app in front of all the others.
            NSApp.activate(ignoringOtherApps: true)
        }

        // A thin line between the two items.
        Divider()

        // "terminate" is macOS's word for quitting.
        Button("Quit Resize Windows") { NSApp.terminate(nil) }
    }
}
