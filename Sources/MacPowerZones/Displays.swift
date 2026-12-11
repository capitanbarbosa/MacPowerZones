import AppKit
import MacPowerZonesCore

struct Display {
    let id: String
    let name: String
    /// Both in Accessibility coordinates.
    let frame: CGRect
    let visible: CGRect

    /// Height of the display whose origin is (0, 0), the pivot for coordinate flips.
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func all() -> [Display] {
        NSScreen.screens.compactMap { screen in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
            else { return nil }
            return Display(
                id: CFUUIDCreateString(nil, uuid) as String,
                name: screen.localizedName,
                frame: Geometry.flip(screen.frame, primaryHeight: primaryHeight),
                visible: Geometry.flip(screen.visibleFrame, primaryHeight: primaryHeight))
        }
    }
}
