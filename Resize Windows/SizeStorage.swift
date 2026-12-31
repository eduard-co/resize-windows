// Saves the list of sizes on the Mac and reads it back when the app opens. It also leaves a copy
// where the Safari button can find it.
//
// The Safari button runs inside Safari, closed off from the rest of the Mac. It can't read this app's
// settings. But apps from the same maker can share one folder, which Apple calls an "app group". So we
// put a small file in that folder. SafariWebExtensionHandler.swift reads it.

import Foundation
import Security

/// Reads and saves the list of sizes. "nonisolated" lets any part of the app use it, not only the
/// part that draws the screen.
nonisolated struct SizeStorage {
    /// Where an app keeps its settings. A test can pass in another place, so that it doesn't touch
    /// the real ones.
    var defaults = UserDefaults.standard

    /// The file for the Safari button, or nil if there is no shared folder.
    var sharedFile = SizeStorage.fileForSafari

    /// The names under which the two parts of the list are saved.
    private static let ownKey = "ownSizes"
    private static let hiddenKey = "hiddenSizes"

    /// Reads the saved list. "?? []" means: if nothing was saved yet, use an empty list.
    func load() -> SizeList {
        SizeList(
            own: defaults.stringArray(forKey: Self.ownKey) ?? [],
            hidden: defaults.stringArray(forKey: Self.hiddenKey) ?? [])
    }

    /// Saves the list, for this app and for the Safari button.
    func save(_ sizes: SizeList) {
        defaults.set(sizes.own.map(\.label), forKey: Self.ownKey)
        defaults.set(sizes.hidden.map(\.label).sorted(), forKey: Self.hiddenKey)
        share(sizes)
    }

    /// Writes the file for the Safari button.
    func share(_ sizes: SizeList) {
        guard let sharedFile else { return }

        // Each size becomes a pair of numbers, because that is what the button works with.
        // "JSON" is a simple way to write lists as text, which nearly every language can read.
        let pairs = { (list: [Resolution]) in list.map { [$0.width, $0.height] } }
        let content = ["own": pairs(sizes.own), "hidden": pairs(Array(sizes.hidden))]

        // "try?" means: if this goes wrong, carry on. The button then shows the ready-made sizes.
        guard let data = try? JSONEncoder().encode(content) else { return }
        try? FileManager.default.createDirectory(
            at: sharedFile.deletingLastPathComponent(), withIntermediateDirectories: true)

        // "atomic" means that the button never sees a file that is only half written.
        try? data.write(to: sharedFile, options: .atomic)
    }

    /// The file in the shared folder. There is no shared folder if the app was built without a
    /// developer team, and then the answer is nil.
    private static var fileForSafari: URL? {
        // The folder's name starts with the team that signed the app, so it isn't written in the
        // code. We ask macOS what this app is allowed to use. Apple calls that an "entitlement".
        let key = "com.apple.security.application-groups" as CFString
        guard
            let app = SecTaskCreateFromSelf(nil),
            let groups = SecTaskCopyValueForEntitlement(app, key, nil) as? [String],
            let group = groups.first,

            // The name starts with the team, such as "AB12CD34EF.com.example". Without a team there is
            // nothing before "com.", and macOS would ask the person for permission. So skip it then.
            !group.hasPrefix("com."),
            let folder = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: group)
        else { return nil }

        return folder.appendingPathComponent("sizes.json")
    }
}
