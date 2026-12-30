// Apple's tools for looking at other apps' windows are old and awkward to use. This file wraps
// them in small, simple functions, so that the rest of the app can just ask for "the title" or
// "the size". You can think of it as a translator between our app and macOS.
//
// Some words you will see here:
//   AXUIElement   Something on the screen that belongs to another app, such as a window.
//   Attribute     One fact about it, such as its title, its size or where it is.
//   AX...         "AX" is short for "accessibility". Apple puts it in front of all these names.
//   CF...         "CF" marks older Apple types, which we turn into ordinary Swift ones.

import ApplicationServices

/// Easy ways to read and change the attributes this app needs.
///
/// An "extension" adds new abilities to something that already exists, here Apple's AXUIElement.
/// "nonisolated" means that any part of the app may use this, not only the part that draws the
/// screen.
nonisolated extension AXUIElement {
    // MARK: - Reading

    /// Reads one attribute, whatever kind of value it is. The functions below build on this one.
    /// The "?" at the end means the answer can be "nil", which is Swift's word for "nothing".
    func attribute(_ name: String) -> CFTypeRef? {
        // An empty box. Apple's function doesn't hand us the answer directly: it puts the answer
        // in this box, and "&" shows it where the box is.
        var value: CFTypeRef?

        // "guard" checks that something is true. If it isn't, the code after "else" runs and we
        // leave. Here: if reading didn't work, answer with nothing.
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else {
            return nil
        }

        return value
    }

    /// Reads an attribute that is text, such as a title. "as?" means: only if it really is text.
    func string(_ name: String) -> String? { attribute(name) as? String }

    /// Reads an attribute that is a yes or a no. If there is no answer, we take it as a no.
    func bool(_ name: String) -> Bool { attribute(name) as? Bool ?? false }

    /// The app's windows, or nil if the app is too busy to answer.
    ///
    /// "No windows" and "no answer" are different things. If we mixed them up, a busy app's
    /// windows would vanish from our list for a moment, although they are still open.
    var windows: [AXUIElement]? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(self, kAXWindowsAttribute as CFString, &value)

        // The app didn't answer in time.
        if result == .cannotComplete { return nil }

        // The app answered. If it gave us no list, use an empty one, which is written "[]".
        return value as? [AXUIElement] ?? []
    }

    /// True if the window is gone for good.
    ///
    /// An app leaves out windows on other desktops when we ask for its list. But if we found such a
    /// window earlier, we can still ask the window itself. Only a closed one no longer exists.
    var isClosed: Bool {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(self, kAXRoleAttribute as CFString, &value)
        return result == .invalidUIElement
    }

    /// Where the window is and how big it is, together in one rectangle.
    var frame: CGRect? {
        // macOS keeps the place and the size separately, so ask for both.
        guard
            let position = axValue(kAXPositionAttribute),
            let dimensions = axValue(kAXSizeAttribute)
        else { return nil }

        // Both answers arrive wrapped up. Prepare two empty boxes, then unwrap into them.
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard
            AXValueGetValue(position, .cgPoint, &origin),
            AXValueGetValue(dimensions, .cgSize, &size)
        else { return nil }

        // "origin" is the window's top-left corner.
        return CGRect(origin: origin, size: size)
    }

    /// True if we are allowed to change this attribute. Some windows, for example, have a fixed
    /// size, and then the answer for the size is no.
    func isSettable(_ name: String) -> Bool {
        var settable: DarwinBoolean = false

        // "&&" means "and": the question has to go through, and the answer has to be yes.
        return AXUIElementIsAttributeSettable(self, name as CFString, &settable) == .success
            && settable.boolValue
    }

    // MARK: - Changing

    // Each function below answers with an AXError. The name is misleading: it also has a value
    // for "it worked", which is called "success".

    /// Moves the window, so that its top-left corner is at this point.
    func setPosition(_ origin: CGPoint) -> AXError {
        // Make our own copy, because Apple's function needs one it could change.
        var origin = origin

        // Wrap the point up the way macOS wants it, then send it.
        guard let value = AXValueCreate(.cgPoint, &origin) else { return .failure }
        return AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, value)
    }

    /// Makes the window this big. This is the line of code the whole app exists for!
    func setSize(_ size: CGSize) -> AXError {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return .failure }
        return AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, value)
    }

    /// Shrinks the window into the Dock (true) or brings it back out (false).
    func setMinimized(_ minimized: Bool) -> AXError {
        AXUIElementSetAttributeValue(
            self, kAXMinimizedAttribute as CFString, minimized as CFBoolean)
    }

    // MARK: - Helper

    /// Reads an attribute that arrives wrapped up, such as a place or a size.
    /// "private" means that only the code in this file can use it.
    private func axValue(_ name: String) -> AXValue? {
        // Make sure it really is that kind of wrapping. If we unwrapped the wrong kind of thing,
        // the app would crash.
        guard let value = attribute(name), CFGetTypeID(value) == AXValueGetTypeID() else {
            return nil
        }

        // "as!" means "I am certain this is an AXValue". We are, because we have just checked.
        return (value as! AXValue)
    }
}
