import Foundation

/// The direction of a dividing line. A vertical line separates left from right.
public enum Axis2D: Equatable { case vertical, horizontal }

/// Which edges of a zone a drag moves. `.all` moves the whole zone.
public struct Edges: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let left = Edges(rawValue: 1)
    public static let right = Edges(rawValue: 2)
    public static let top = Edges(rawValue: 4)
    public static let bottom = Edges(rawValue: 8)
    public static let all: Edges = [.left, .right, .top, .bottom]
}

private let tolerance = 1e-6

private func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
    min(max(value, low), high)
}

/// The offset that puts the closest of `values` on the closest candidate, or 0 if none is within `threshold`.
private func snapOffset(_ values: [Double], _ candidates: [Double], _ threshold: Double) -> Double {
    guard threshold > 0 else { return 0 }
    var best: Double?
    for value in values {
        for candidate in candidates {
            let offset = candidate - value
            if abs(offset) <= threshold, abs(offset) < abs(best ?? .infinity) { best = offset }
        }
    }
    return best ?? 0
}

extension ZoneLayout {
    @discardableResult
    public mutating func split(_ index: Int, _ axis: Axis2D, at position: Double) -> Bool {
        guard zones.indices.contains(index) else { return false }
        let zone = zones[index]
        var first = zone, second = zone
        switch axis {
        case .vertical:
            guard position - zone.minX >= ZoneLayout.minSize - tolerance,
                  zone.maxX - position >= ZoneLayout.minSize - tolerance else { return false }
            first.w = position - zone.minX
            second.x = position
            second.w = zone.maxX - position
        case .horizontal:
            guard position - zone.minY >= ZoneLayout.minSize - tolerance,
                  zone.maxY - position >= ZoneLayout.minSize - tolerance else { return false }
            first.h = position - zone.minY
            second.y = position
            second.h = zone.maxY - position
        }
        zones[index] = first
        zones.insert(second, at: index + 1)
        return true
    }

    /// Adds a zone in the middle of the screen and returns its index.
    @discardableResult
    public mutating func addZone() -> Int {
        zones.append(FracRect(x: 0.35, y: 0.35, w: 0.3, h: 0.3))
        return zones.count - 1
    }

    /// Moves a zone to a new place in the stacking order (clamped) and returns where it ended up.
    /// Later zones sit on top of earlier ones.
    @discardableResult
    public mutating func reorder(_ index: Int, to newIndex: Int) -> Int {
        guard zones.indices.contains(index) else { return index }
        let target = min(max(newIndex, 0), zones.count - 1)
        zones.insert(zones.remove(at: index), at: target)
        return target
    }

    /// Removes a zone. A layout always keeps at least one.
    @discardableResult
    public mutating func removeZone(_ index: Int) -> Bool {
        guard zones.count > 1, zones.indices.contains(index) else { return false }
        zones.remove(at: index)
        return true
    }
}

extension FracRect {
    /// This zone after dragging `edges` by (dx, dy), as fractions of the screen.
    /// Stays on screen, keeps the minimum size, and sticks to the screen edges and
    /// to the edges of `others` when within `snapX` / `snapY`.
    public func dragged(_ edges: Edges, dx: Double = 0, dy: Double = 0,
                        others: [FracRect] = [], snapX: Double = 0, snapY: Double = 0) -> FracRect {
        let xs = [0.0, 1.0] + others.flatMap { [$0.minX, $0.maxX] }
        let ys = [0.0, 1.0] + others.flatMap { [$0.minY, $0.maxY] }
        let minSize = ZoneLayout.minSize

        if edges == .all {
            var moveX = dx + snapOffset([minX + dx, maxX + dx], xs, snapX)
            var moveY = dy + snapOffset([minY + dy, maxY + dy], ys, snapY)
            moveX = clamp(moveX, -minX, 1 - maxX)
            moveY = clamp(moveY, -minY, 1 - maxY)
            return FracRect(x: x + moveX, y: y + moveY, w: w, h: h)
        }

        var left = minX, right = maxX, top = minY, bottom = maxY
        if edges.contains(.left) {
            left = clamp(left + dx + snapOffset([left + dx], xs, snapX), 0, right - minSize)
        }
        if edges.contains(.right) {
            right = clamp(right + dx + snapOffset([right + dx], xs, snapX), left + minSize, 1)
        }
        if edges.contains(.top) {
            top = clamp(top + dy + snapOffset([top + dy], ys, snapY), 0, bottom - minSize)
        }
        if edges.contains(.bottom) {
            bottom = clamp(bottom + dy + snapOffset([bottom + dy], ys, snapY), top + minSize, 1)
        }
        return FracRect(x: left, y: top, w: right - left, h: bottom - top)
    }
}
