import ApplicationServices
import Foundation

enum WindowController {
    /// The movable window under a point, ignoring our own and full screen windows.
    static func window(at point: CGPoint) -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
              let element = hit else { return nil }

        let window: AXUIElement
        if string(element, kAXRoleAttribute) == kAXWindowRole {
            window = element
        } else if let value = attribute(element, kAXWindowAttribute),
                  CFGetTypeID(value) == AXUIElementGetTypeID() {
            window = value as! AXUIElement
        } else {
            return nil
        }

        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &settable)
        let fullScreen = (attribute(window, "AXFullScreen") as? Bool) ?? false
        guard pid != getpid(), settable.boolValue, !fullScreen else { return nil }
        return window
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = attribute(window, kAXPositionAttribute),
              let extent = attribute(window, kAXSizeAttribute),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// Moves and resizes a window, then checks the result and retries a few times.
    /// Right after a drag ends many apps ignore the size change, so a single pass isn't enough.
    /// Size goes before and after position: apps clamp a resize against the old origin.
    static func setFrame(_ frame: CGRect, of window: AXUIElement, attempt: Int = 0) {
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        let app = AXUIElementCreateApplication(pid)
        // Enhanced UI makes some apps animate or ignore programmatic resizes.
        let enhanced = attribute(app, "AXEnhancedUserInterface") as? Bool ?? false
        if enhanced { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }
        defer {
            if enhanced { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
        }

        var origin = frame.origin
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin),
              let extent = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)

        guard attempt < 4 else { return }
        if let actual = Self.frame(of: window),
           abs(actual.width - frame.width) <= 2, abs(actual.height - frame.height) <= 2,
           abs(actual.minX - frame.minX) <= 2, abs(actual.minY - frame.minY) <= 2 { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            setFrame(frame, of: window, attempt: attempt + 1)
        }
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }
}
