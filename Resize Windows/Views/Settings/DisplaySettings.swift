// The Displays tab of the settings: the switch for remembering where windows are, and the sets of
// displays the app remembers. LayoutKeeper.swift does the remembering.

import SwiftUI

/// Everything in the Displays tab.
struct DisplaySettings: View {
    /// The app's shared memory. It holds the switch.
    @EnvironmentObject private var model: AppModel

    /// The helper that remembers the windows. This view is drawn again when its list changes.
    @ObservedObject var keeper: LayoutKeeper

    /// The switch, and under it the list. The list is only there while the switch is on.
    var body: some View {
        SettingsPage {
            SettingsBox {
                Toggle(isOn: $model.remembersLayouts) {
                    SettingsLabel(
                        title: "Remember windows per display",
                        explanation: """
                            When you connect or disconnect a display, windows go back to the size \
                            and place they last had.
                            """)
                }
                .toggleStyle(.switch)
                .settingsRow()
            }

            if model.remembersLayouts, !keeper.remembered.isEmpty { list }
        }
    }

    /// The sets of displays, with a line of text that says how long they are remembered.
    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsTitle(title: "Remembered displays").padding(.horizontal, 14)

            SettingsBox {
                ForEach(keeper.remembered) { item in
                    // A line above every row except the first.
                    if item.id != keeper.remembered.first?.id { SettingsLine() }
                    row(item)
                }
            }

            Text("A window's place is remembered until it closes or Resize Windows quits.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
        }
    }

    /// One set of displays.
    private func row(_ item: RememberedDisplays) -> some View {
        HStack(spacing: 14) {
            Image(systemName: item.isOnlyBuiltIn ? "laptopcomputer" : "display")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 26)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.name).lineLimit(1).truncationMode(.middle)
                Text("\(item.windowCount) windows").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // The displays you use now can't be forgotten: two seconds later they would be back.
            if item.isConnected {
                SettingsStatus(text: "Connected now", color: .green)
            } else {
                Button("Forget") { keeper.forget(item.id) }
                    .fixedSize()
                    .accessibilityLabel("Forget \(item.name)")
            }
        }
        .settingsRow()
    }
}
