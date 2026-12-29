import AppKit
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

    /// Visible, movable, non-fullscreen windows on screen excluding `excluded` (if given).
    /// Filters candidate PIDs via `CGWindowListCopyWindowInfo` first so we only query AX
    /// for processes that actually have a layer-0 window on screen.
    static func onScreenWindows(excluding excluded: AXUIElement? = nil) -> [(element: AXUIElement, frame: CGRect)] {
        let myPID = getpid()
        var candidatePIDs = Set<pid_t>()
        if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            for info in list {
                guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                      let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != myPID,
                      let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                      let w = bounds["Width"], let h = bounds["Height"], w > 50, h > 50 else { continue }
                candidatePIDs.insert(pid)
            }
        }
        guard !candidatePIDs.isEmpty else { return [] }

        var results: [(element: AXUIElement, frame: CGRect)] = []
        for pid in candidatePIDs {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.15)
            guard let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] else { continue }
            for w in windows {
                if let excluded, CFEqual(w, excluded) { continue }
                let fullScreen = (attribute(w, "AXFullScreen") as? Bool) ?? false
                let minimized = (attribute(w, kAXMinimizedAttribute) as? Bool) ?? false
                guard !fullScreen, !minimized else { continue }
                var settable: DarwinBoolean = false
                AXUIElementIsAttributeSettable(w, kAXPositionAttribute as CFString, &settable)
                guard settable.boolValue, let f = frame(of: w), f.width > 50, f.height > 50 else { continue }
                results.append((w, f))
            }
        }
        return results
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

    /// Lightweight frame update for live linked resizing during mouse drags.
    static func fastSetFrame(_ frame: CGRect, of window: AXUIElement) {
        var origin = frame.origin
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin),
              let extent = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }
}
