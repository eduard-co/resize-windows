import AppKit
import SwiftUI

@main
struct ResizeWindowsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Resize Windows", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 680, minHeight: 440)
        }
        .defaultSize(width: 820, height: 560)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Refresh Windows") {
                    Task { await model.refresh() }
                }
                .keyboardShortcut("r")
                .disabled(!model.hasPermission)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed for `swift run`, where there is no app bundle to declare this.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
