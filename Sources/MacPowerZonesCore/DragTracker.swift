import Foundation
import CoreGraphics

/// Decides whether a mouse drag is a window move (shows zones) or a window resize.
public struct DragTracker {
    public let startFrame: CGRect
    public var shiftHeld = false
    public private(set) var isMoving = false
    public private(set) var isResizing = false
    private var cancelled = false

    public init(startFrame: CGRect) { self.startFrame = startFrame }

    /// A move changes the origin and keeps the size; a resize changes the size.
    public mutating func observe(frame: CGRect) {
        if isMoving || isResizing { return }
        let moved = abs(frame.minX - startFrame.minX) > 1 || abs(frame.minY - startFrame.minY) > 1
        let sizeChanged = abs(frame.width - startFrame.width) > 1 || abs(frame.height - startFrame.height) > 1
        if sizeChanged {
            isResizing = true
        } else if moved {
            isMoving = true
        }
    }

    public mutating func cancel() { cancelled = true }

    public var showsZones: Bool { isMoving && shiftHeld && !cancelled }
}
