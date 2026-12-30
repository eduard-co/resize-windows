// Opens the app by itself when the person logs in to their Mac. macOS calls such an app a "login
// item", and it keeps the list of them: in System Settings, under Login Items. This file asks macOS
// whether we are on that list, and puts us on it or takes us off.

// AppKit is Apple's toolkit for Mac apps. ServiceManagement is the part of macOS that keeps the
// list.
import AppKit
import ServiceManagement

/// Everything about opening at login, in one place.
///
/// An "enum" is normally a list of choices. This one has no choices: it is only used as a named box
/// to keep related things together.
enum LoginItem {
    /// True if macOS will open the app at login.
    ///
    /// We never save this ourselves. The person can also change it in System Settings, so only
    /// macOS knows the right answer.
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// True if the app is on the list, but the person has to allow it in System Settings first.
    /// That happens when they turned it off there before.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// Puts the app on the list, or takes it off. "throws" means that this can go wrong, and that
    /// whoever uses it has to say what happens then.
    static func turn(on: Bool) throws {
        if on {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    /// Opens the page in System Settings with the list.
    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }

    /// Did macOS open the app because the person logged in, or did the person open it themselves?
    ///
    /// When macOS opens an app, it sends a message, called an "event", that says so. At login there
    /// is a small note inside it. This looks for that note.
    static func isLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        // "guard" stops here if there is no message, or if it is about something else.
        guard let event, event.eventID == AEEventID(kAEOpenApplication) else { return false }

        // The long names are Apple's. The first is where the note is, the second is what it says.
        let note = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))
        return note?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}
