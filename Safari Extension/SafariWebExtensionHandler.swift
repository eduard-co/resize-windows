// Safari needs a small piece of Swift inside every extension, even if it has nothing to do. The
// real work happens in the "Resources" folder, in the files that end in ".js".

import Foundation

/// Safari looks for this class by its name, which is also written in this folder's `Info.plist`.
/// It would answer if the toolbar button sent a message to the Mac app. The button doesn't do that
/// yet, so this only says "done".
class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        context.completeRequest(returningItems: nil)
    }
}
