// macOS doesn't let an app touch other apps' windows unless the person using the Mac allows it.
// That permission is called "Accessibility", because it was made for tools that help people with
// disabilities use their Mac. This file checks whether we have it, and asks for it.

import ApplicationServices

// The Debug build, the version for developers, also needs the lock that DebugOptions.swift uses.
#if DEBUG
import Synchronization
#endif

/// Everything about the permission, in one place.
///
/// An "enum" is normally a list of choices. This one has no choices: it is only used as a named
/// box to keep two related things together.
///
/// "nonisolated" means that any part of the app may use this. Without it, only the part that
/// draws the screen could.
nonisolated enum AccessibilityPermission {
    /// True if the person has allowed this app to see and resize other apps' windows.
    static var isGranted: Bool {
        // The Debug menu can pretend that we don't have it, to show the permission screen.
        #if DEBUG
        if DebugOptions.hidesPermission.withLock({ $0 }) { return false }
        #endif

        return AXIsProcessTrusted()
    }

    /// Shows the system prompt and adds the app to the list in System Settings.
    /// The app can only ask. The person has to turn on the switch themselves.
    static func request() {
        // The name of the option that means "show the prompt". Apple's code is older than Swift,
        // so the name has to be turned into ordinary Swift text first.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String

        // Ask macOS, with that option switched on. "_ =" means we ignore the answer, because
        // isGranted above can tell us at any time.
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }
}
