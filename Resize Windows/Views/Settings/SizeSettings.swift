// The Sizes tab of the settings. At the top people add their own sizes, and below that they choose
// which of the ready-made sizes they want to see. SizeList.swift holds the rules.

import SwiftUI

/// Everything in the Sizes tab.
struct SizeSettings: View {
    /// The app's shared memory. It holds the list of sizes and saves every change.
    @EnvironmentObject private var model: AppModel

    /// The own sizes, and the ready-made ones.
    var body: some View {
        SettingsPage {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SettingsTitle(title: "Your sizes")
                    Spacer()

                    // How many there are, such as "3 of 8".
                    Text("\(String(model.sizes.own.count)) of \(String(SizeList.mostOwn))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 14)

                SettingsBox {
                    if !model.sizes.own.isEmpty {
                        ownSizes
                        SettingsLine()
                    }

                    NewSizeView()
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SettingsTitle(title: "Sizes to show")
                    Spacer()
                    Button("Show All") { model.sizes.showAll() }
                        .disabled(model.sizes.hidden.isEmpty)
                }
                .padding(.horizontal, 14)

                builtInSizes

                Text("The main window, the menu bar and the Safari button show these sizes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
            }
        }
    }

    /// The sizes the person added. Each has a small cross to remove it.
    private var ownSizes: some View {
        // As many on a line as fit, and the rest on the next line.
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 124), spacing: 8, alignment: .leading)],
            alignment: .leading, spacing: 8
        ) {
            ForEach(model.sizes.own) { size in
                HStack(spacing: 8) {
                    Text(size.label).monospacedDigit().fixedSize()

                    Button {
                        model.sizes.remove(size)
                    } label: {
                        Image(systemName: "xmark")
                            .imageScale(.small)
                            .foregroundStyle(.secondary)

                            // Makes the empty space around the cross clickable too.
                            .frame(width: 20, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(size.label)")
                    .help("Remove \(size.label)")
                }
                .padding(.leading, 12)
                .padding(.trailing, 4)
                .frame(height: 28)
                .background(.primary.opacity(0.07), in: Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    /// The three columns with a checkbox for every ready-made size.
    private var builtInSizes: some View {
        // The columns become as tall as the longest one.
        HStack(alignment: .top, spacing: 10) {
            ForEach(AspectRatio.allCases) { ratio in
                VStack(alignment: .leading, spacing: 9) {
                    SizeGroupTitle(group: .ratio(ratio)).padding(.bottom, 2)

                    ForEach(ratio.resolutions) { checkbox(for: $0) }
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    .primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The checkbox for one size. The last one that is on can't be turned off.
    private func checkbox(for size: Resolution) -> some View {
        // A "binding" is a value that a view can read and change. This one asks the list, and tells
        // it about a click.
        let isOn = Binding(
            get: { model.sizes.isShown(size) },
            set: { model.sizes.show(size, $0) })

        return Toggle(isOn: isOn) {
            Text(size.label)
                .monospacedDigit()
                .foregroundStyle(isOn.wrappedValue ? .primary : .secondary)
        }
        .toggleStyle(.checkbox)
        .disabled(isOn.wrappedValue && !model.sizes.canHide(size))
    }
}

/// The two boxes for typing a new size, and the button that adds it.
private struct NewSizeView: View {
    /// The app's shared memory. The new size goes in there.
    @EnvironmentObject private var model: AppModel

    /// The typed width and height, kept as text.
    @State private var width = ""
    @State private var height = ""

    /// Which box gets what you type. After adding a size, that is the first one again.
    @FocusState private var isWidthFocused: Bool

    /// The boxes, the button, and a small text that says what is wrong, all on one line.
    var body: some View {
        HStack(spacing: 8) {
            field("Width", text: $width).focused($isWidthFocused)
            Text(verbatim: "×").foregroundStyle(.secondary).accessibilityHidden(true)
            field("Height", text: $height)
            Button("Add", action: add).disabled(!canAdd).fixedSize()

            Text(problem)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .settingsRow()
    }

    /// Makes one of the two boxes. Pressing Return in it does the same as the button.
    private func field(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.roundedBorder)
            .monospacedDigit()
            .frame(width: 72)
            .onSubmit(add)
    }

    /// The typed text as a size, or nothing if it isn't one.
    private var size: Resolution? { Resolution(width: width, height: height) }

    /// Can the typed size be added?
    private var canAdd: Bool { size != nil && problem.isEmpty }

    /// Why the typed size can't be added. It is empty if nothing is wrong, or if the person is still
    /// typing.
    private var problem: String {
        guard !width.isEmpty, !height.isEmpty else { return "" }

        guard let size else {
            let allowed = Resolution.allowed

            return String(localized: """
                Use whole numbers from \(String(allowed.lowerBound)) to \(String(allowed.upperBound))
                """)
        }

        if model.sizes.contains(size) { return String(localized: "Already in the list") }

        // A ready-made size that was turned off needs no extra room.
        if model.sizes.isFull, !SizeList.builtIn.contains(size) {
            return String(localized: "The list is full. Remove a size first.")
        }

        return ""
    }

    /// Adds the size and empties the boxes for the next one.
    private func add() {
        guard canAdd, let size else { return }
        model.sizes.add(size)
        width = ""
        height = ""
        isWidthFocused = true
    }
}
