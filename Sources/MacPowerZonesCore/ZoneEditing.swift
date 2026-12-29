import Foundation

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

    /// Returns a copy of the layout after dragging `edges` of zone `index` by `(dx, dy)`.
    /// Any neighboring zone whose opposite edge aligns with the dragged edge and overlaps
    /// perpendicularly moves along with it, preserving shared boundaries and enforcing
    /// `ZoneLayout.minSize` on every affected zone.
    public func resizingShared(index: Int, edges: Edges, dx: Double = 0, dy: Double = 0,
                               snapX: Double = 0, snapY: Double = 0) -> ZoneLayout {
        guard zones.indices.contains(index), edges != .all, !edges.isEmpty else { return self }
        let edgeTol = 1e-4
        let original = zones[index]
        var result = zones
        let minSize = ZoneLayout.minSize

        func overlaps(_ aMin: Double, _ aMax: Double, _ bMin: Double, _ bMax: Double) -> Bool {
            min(aMax, bMax) - max(aMin, bMin) > edgeTol
        }

        // Horizontal resize (.left or .right)
        if edges.contains(.left) || edges.contains(.right) {
            let movingLeft = edges.contains(.left)
            let edgeX = movingLeft ? original.minX : original.maxX
            let neighbors = zones.indices.filter { i in
                guard i != index else { return false }
                let other = zones[i]
                let opp = movingLeft ? other.maxX : other.minX
                return abs(opp - edgeX) <= edgeTol && overlaps(original.minY, original.maxY, other.minY, other.maxY)
            }
            let neighborSet = Set(neighbors)
            let xs = [0.0, 1.0] + zones.indices
                .filter { $0 != index && !neighborSet.contains($0) }
                .flatMap { [zones[$0].minX, zones[$0].maxX] }
            var targetX = edgeX + dx + snapOffset([edgeX + dx], xs, snapX)

            var low = 0.0, high = 1.0
            if movingLeft {
                high = min(high, original.maxX - minSize)
                for n in neighbors { low = max(low, zones[n].minX + minSize) }
            } else {
                low = max(low, original.minX + minSize)
                for n in neighbors { high = min(high, zones[n].maxX - minSize) }
            }
            targetX = clamp(targetX, low, high)

            var updated = result[index]
            if movingLeft {
                updated = FracRect(x: targetX, y: updated.y, w: updated.maxX - targetX, h: updated.h)
            } else {
                updated = FracRect(x: updated.x, y: updated.y, w: targetX - updated.minX, h: updated.h)
            }
            result[index] = updated

            for n in neighbors {
                let nz = result[n]
                if movingLeft {
                    result[n] = FracRect(x: nz.x, y: nz.y, w: targetX - nz.minX, h: nz.h)
                } else {
                    result[n] = FracRect(x: targetX, y: nz.y, w: nz.maxX - targetX, h: nz.h)
                }
            }
        }

        // Vertical resize (.top or .bottom)
        if edges.contains(.top) || edges.contains(.bottom) {
            let movingTop = edges.contains(.top)
            let edgeY = movingTop ? original.minY : original.maxY
            let neighbors = zones.indices.filter { i in
                guard i != index else { return false }
                let other = zones[i]
                let opp = movingTop ? other.maxY : other.minY
                return abs(opp - edgeY) <= edgeTol && overlaps(original.minX, original.maxX, other.minX, other.maxX)
            }
            let neighborSet = Set(neighbors)
            let ys = [0.0, 1.0] + zones.indices
                .filter { $0 != index && !neighborSet.contains($0) }
                .flatMap { [zones[$0].minY, zones[$0].maxY] }
            var targetY = edgeY + dy + snapOffset([edgeY + dy], ys, snapY)

            var low = 0.0, high = 1.0
            if movingTop {
                high = min(high, original.maxY - minSize)
                for n in neighbors { low = max(low, zones[n].minY + minSize) }
            } else {
                low = max(low, original.minY + minSize)
                for n in neighbors { high = min(high, zones[n].maxY - minSize) }
            }
            targetY = clamp(targetY, low, high)

            var updated = result[index]
            if movingTop {
                updated = FracRect(x: updated.x, y: targetY, w: updated.w, h: updated.maxY - targetY)
            } else {
                updated = FracRect(x: updated.x, y: updated.y, w: updated.w, h: targetY - updated.minY)
            }
            result[index] = updated

            for n in neighbors {
                let nz = result[n]
                if movingTop {
                    result[n] = FracRect(x: nz.x, y: nz.y, w: nz.w, h: targetY - nz.minY)
                } else {
                    result[n] = FracRect(x: nz.x, y: targetY, w: nz.w, h: nz.maxY - targetY)
                }
            }
        }

        return ZoneLayout(zones: result)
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
