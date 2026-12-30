// The window with the live log. It opens from the Debug menu, and it is only in the Debug build,
// the version for developers. DebugLog.swift collects the lines that it shows.

#if DEBUG
import AppKit
import SwiftUI

/// Opens the window.
///
/// An "enum" is normally a list of choices. This one has none and is only used as a named box.
enum DebugLogWindow {
    /// The window, once it has been opened. It is kept, so that there is never more than one.
    private static var panel: NSPanel?

    /// Shows the window, and makes it first if needed.
    static func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    /// Makes the window. It is a "panel", Apple's word for a small helper window. The rest of the
    /// app doesn't count panels as its own window, so this one doesn't affect the Dock icon.
    private static func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 620, height: 360),
            styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered,
            defer: false)
        panel.title = "Live Log"

        // Stay on the screen while another app is in front, because that is when you need it.
        panel.hidesOnDeactivate = false

        // Closing it only hides it, so that it can be shown again.
        panel.isReleasedWhenClosed = false

        // A "hosting view" lets a SwiftUI view live inside an AppKit window.
        panel.contentView = NSHostingView(rootView: DebugLogView())
        panel.contentMinSize = CGSize(width: 420, height: 200)

        // Start in the middle, and after that where it was last time.
        panel.center()
        panel.setFrameAutosaveName("DebugLog")
        return panel
    }
}

/// What is inside the window. "verbatim" means: exactly this text, in every language.
private struct DebugLogView: View {
    /// The lines. When one is added, the window redraws by itself.
    @ObservedObject private var log = DebugLog.shared

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                // "Lazy" means that only the lines you can see are made, which keeps it fast.
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(log.lines) { line in
                        Text(verbatim: Self.text(line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .padding(8)
            }

            // Keep the newest line in view, unless someone scrolls up.
            .defaultScrollAnchor(.bottom)

            Divider()
            bottomBar
        }
    }

    /// The numbers and buttons under the lines.
    private var bottomBar: some View {
        HStack {
            Text(verbatim: scanSummary)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Spacer()

            Toggle(isOn: $log.showsEveryScan) { Text(verbatim: "Every scan") }

            Button {
                // Put all the lines on the clipboard, ready to paste.
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(
                    log.lines.map { Self.text($0) }.joined(separator: "\n"), forType: .string)
            } label: {
                Text(verbatim: "Copy")
            }

            Button {
                log.clear()
            } label: {
                Text(verbatim: "Clear")
            }
        }
        .controlSize(.small)
        .font(.system(size: 11))
        .padding(8)
    }

    /// Such as "Scan: 12 ms, average 14 ms, slowest 80 ms".
    private var scanSummary: String {
        guard let last = log.lastScan, log.scanCount > 0 else { return "No scans yet" }
        let average = log.totalScanTime / log.scanCount
        return "Scan: \(last.text), average \(average.text), slowest \(log.slowestScan.text)"
    }

    /// A line with the time in front of it.
    private static func text(_ line: DebugLog.Line) -> String {
        let time = line.time.formatted(
            .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
        return "\(time)  \(line.text)"
    }
}
#endif
