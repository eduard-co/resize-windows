// Tests are small programs that check the app for us. The ones in this file check that the app can
// tell whether it was opened by logging in to the Mac or by the person themselves. They never
// change the real setting on this Mac.

import AppKit
import XCTest

// "@testable" lets the tests use parts of the app that are normally hidden from other code.
@testable import Resize_Windows

/// Checks how the app reads the message that macOS sends when it opens an app.
@MainActor
final class LoginItemTests: XCTestCase {
    /// The message at login has a note inside that says so.
    func testRecognizesALogin() {
        let event = makeEvent(kAEOpenApplication, note: keyAELaunchedAsLogInItem)
        XCTAssertTrue(LoginItem.isLogin(event))
    }

    /// Opening the app from the Dock or Finder sends the same message without the note.
    func testOpeningItYourselfIsNotALogin() {
        XCTAssertFalse(LoginItem.isLogin(makeEvent(kAEOpenApplication, note: nil)))
        XCTAssertFalse(LoginItem.isLogin(nil))
    }

    /// Another message with the same note doesn't count.
    func testOtherMessagesAreNotALogin() {
        let event = makeEvent(kAEReopenApplication, note: keyAELaunchedAsLogInItem)
        XCTAssertFalse(LoginItem.isLogin(event))
    }

    /// Makes a pretend message, with or without a note.
    private func makeEvent(_ id: AEEventID, note: OSType?) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: id,
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))

        if let note {
            event.setParam(
                NSAppleEventDescriptor(enumCode: note),
                forKeyword: AEKeyword(keyAEPropData))
        }

        return event
    }
}
