import Foundation
import CoreGraphics

public enum Geometry {
    /// Screen frame of a zone. Screen edges get the full gap, shared edges half each.
    public static func frame(of zone: FracRect, in visible: CGRect, gap: Double) -> CGRect {
        func inset(atEdge: Bool) -> Double { atEdge ? gap : gap / 2 }
        let left = visible.minX + zone.minX * visible.width + inset(atEdge: zone.minX < 1e-6)
        let right = visible.minX + zone.maxX * visible.width - inset(atEdge: zone.maxX > 1 - 1e-6)
        let top = visible.minY + zone.minY * visible.height + inset(atEdge: zone.minY < 1e-6)
        let bottom = visible.minY + zone.maxY * visible.height - inset(atEdge: zone.maxY > 1 - 1e-6)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Converts between AppKit (y up) and Accessibility (y down) screen coordinates.
    public static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public static func flip(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}
