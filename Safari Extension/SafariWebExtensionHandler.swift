// Safari needs a small piece of Swift inside every extension. Ours answers one question from the
// toolbar button: which sizes did the person add or turn off in the app?
//
// The rest of the work happens in the "Resources" folder, in the files that end in ".js".

import Foundation
import SafariServices
import Security

/// Safari looks for this class by its name, which is also written in this folder's `Info.plist`.
class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    /// Safari calls this when the button asks something. There is only one question, so we don't have
    /// to look at what it was.
    func beginRequest(with context: NSExtensionContext) {
        let answer = NSExtensionItem()
        answer.userInfo = [SFExtensionMessageKey: savedSizes()]
        context.completeRequest(returningItems: [answer])
    }

    /// Reads the file that the app left for us. SizeStorage.swift in the app writes it. If there is
    /// no such file, the answer is empty, and the button shows all the ready-made sizes.
    private func savedSizes() -> [String: Any] {
        guard
            let file = sharedFolder?.appendingPathComponent("sizes.json"),
            let data = try? Data(contentsOf: file),
            let sizes = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }

        return sizes
    }

    /// The folder that the app and this extension share. Its name is in our "entitlements", the list
    /// of things macOS allows us to use. It is nil, which means "nothing", if there is no such folder.
    private var sharedFolder: URL? {
        let key = "com.apple.security.application-groups" as CFString
        guard
            let extensionTask = SecTaskCreateFromSelf(nil),
            let groups = SecTaskCopyValueForEntitlement(extensionTask, key, nil) as? [String],
            let group = groups.first,

            // The name starts with the team that signed the app. Without a team, there is no folder.
            !group.hasPrefix("com.")
        else { return nil }

        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }
}
