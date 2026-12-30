import ApplicationServices

/// Typed access to the attributes this app needs.
nonisolated extension AXUIElement {
    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else {
            return nil
        }
        return value
    }

    func string(_ name: String) -> String? { attribute(name) as? String }

    func bool(_ name: String) -> Bool { attribute(name) as? Bool ?? false }

    /// The app's windows, or nil if the app is too busy to answer.
    var windows: [AXUIElement]? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(self, kAXWindowsAttribute as CFString, &value)
        if result == .cannotComplete { return nil }
        return value as? [AXUIElement] ?? []
    }

    var frame: CGRect? {
        guard
            let position = axValue(kAXPositionAttribute),
            let dimensions = axValue(kAXSizeAttribute)
        else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard
            AXValueGetValue(position, .cgPoint, &origin),
            AXValueGetValue(dimensions, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    func isSettable(_ name: String) -> Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(self, name as CFString, &settable) == .success
            && settable.boolValue
    }

    func setPosition(_ origin: CGPoint) -> AXError {
        var origin = origin
        guard let value = AXValueCreate(.cgPoint, &origin) else { return .failure }
        return AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, value)
    }

    func setSize(_ size: CGSize) -> AXError {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return .failure }
        return AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, value)
    }

    func setMinimized(_ minimized: Bool) -> AXError {
        AXUIElementSetAttributeValue(
            self, kAXMinimizedAttribute as CFString, minimized as CFBoolean)
    }

    private func axValue(_ name: String) -> AXValue? {
        guard let value = attribute(name), CFGetTypeID(value) == AXValueGetTypeID() else {
            return nil
        }
        return (value as! AXValue)
    }
}
