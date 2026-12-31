// The building blocks of the settings window: a page, a rounded box with rows in it, and a small
// colored dot with a word beside it. The three tabs are made of these, so that they look the same.

import SwiftUI

/// One tab. It stacks its boxes from top to bottom and is exactly as tall as they are.
///
/// "Content" stands for whatever is put inside. "@ViewBuilder" lets us simply list those views.
struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content

    /// Every tab is equally wide. The text has to fit in every language, so check this when you add
    /// one.
    var body: some View {
        VStack(alignment: .leading, spacing: 18) { content }
            .padding(20)
            .frame(width: 640)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A rounded gray box. It has the same look as the columns of sizes in the main window.
struct SettingsBox<Content: View>: View {
    @ViewBuilder var content: Content

    /// The contents below each other, with the box behind them.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                .primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The thin line between two rows in a box.
struct SettingsLine: View {
    var body: some View { Divider().padding(.horizontal, 14) }
}

/// The name above a box.
struct SettingsTitle: View {
    /// The text. "LocalizedStringKey" means that it is shown in the language of the person's Mac.
    let title: LocalizedStringKey

    var body: some View {
        // Tell VoiceOver, which reads the screen aloud, that this is a heading.
        Text(title).font(.headline).accessibilityAddTraits(.isHeader)
    }
}

/// The name of a setting, with a smaller explanation under it if it needs one.
struct SettingsLabel: View {
    let title: LocalizedStringKey
    var explanation: LocalizedStringKey?

    /// "fixedSize" gives the text as many lines as it needs, so that it is never cut off.
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)

            if let explanation {
                Text(explanation).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An "extension" adds something new to code that already exists, here to every view.
extension View {
    /// The empty space around everything in a row.
    func settingsRow() -> some View {
        padding(.horizontal, 14).padding(.vertical, 11).frame(minHeight: 44)
    }
}

/// A colored dot with a word, such as a green one with "Allowed".
struct SettingsStatus: View {
    let text: LocalizedStringKey
    let color: Color

    /// The word says the same as the color, so nobody has to see the color to understand it.
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(text).foregroundStyle(.secondary)
        }
        .fixedSize()
    }
}
