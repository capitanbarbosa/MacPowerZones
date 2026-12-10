import Foundation

/// The direction of a divider line. A vertical line separates left from right.
public enum Axis2D: Equatable { case vertical, horizontal }

public struct ZoneDivider: Equatable {
    public let axis: Axis2D
    public var position: Double
    public let start, end: Double
    /// Zone indices left of (or above) the line.
    public let before: [Int]
    /// Zone indices right of (or below) the line.
    public let after: [Int]
}

private let tolerance = 1e-6

private extension FracRect {
    /// Extent across a line of the given axis.
    func low(_ axis: Axis2D) -> Double { axis == .vertical ? minX : minY }
    func high(_ axis: Axis2D) -> Double { axis == .vertical ? maxX : maxY }
    /// Extent along a line of the given axis.
    func from(_ axis: Axis2D) -> Double { axis == .vertical ? minY : minX }
    func to(_ axis: Axis2D) -> Double { axis == .vertical ? maxY : maxX }

    mutating func setLow(_ axis: Axis2D, _ value: Double) {
        if axis == .vertical { w = maxX - value; x = value } else { h = maxY - value; y = value }
    }
    mutating func setHigh(_ axis: Axis2D, _ value: Double) {
        if axis == .vertical { w = value - x } else { h = value - y }
    }
}

extension ZoneLayout {
    @discardableResult
    public mutating func split(_ index: Int, _ axis: Axis2D, at position: Double) -> Bool {
        guard zones.indices.contains(index) else { return false }
        let zone = zones[index]
        guard position - zone.low(axis) >= ZoneLayout.minSize - tolerance,
              zone.high(axis) - position >= ZoneLayout.minSize - tolerance else { return false }
        var first = zone, second = zone
        first.setHigh(axis, position)
        second.setLow(axis, position)
        zones[index] = first
        zones.insert(second, at: index + 1)
        return true
    }

    @discardableResult
    public mutating func merge(_ a: Int, _ b: Int) -> Bool {
        guard a != b, zones.indices.contains(a), zones.indices.contains(b) else { return false }
        let p = zones[a], q = zones[b]
        let x = min(p.minX, q.minX), y = min(p.minY, q.minY)
        let union = FracRect(x: x, y: y, w: max(p.maxX, q.maxX) - x, h: max(p.maxY, q.maxY) - y)
        guard abs(union.area - p.area - q.area) < tolerance else { return false }
        zones[min(a, b)] = union
        zones.remove(at: max(a, b))
        return true
    }

    public func dividers() -> [ZoneDivider] {
        var result: [ZoneDivider] = []
        for axis in [Axis2D.vertical, .horizontal] {
            var positions: [Double] = []
            for zone in zones where zone.high(axis) < 1 - tolerance {
                if !positions.contains(where: { abs($0 - zone.high(axis)) < tolerance }) {
                    positions.append(zone.high(axis))
                }
            }
            for position in positions.sorted() {
                var before = zones.indices.filter { abs(zones[$0].high(axis) - position) < tolerance }
                var after = zones.indices.filter { abs(zones[$0].low(axis) - position) < tolerance }
                // Group the zones that face each other; each group moves on its own.
                while !before.isEmpty {
                    var left = [before.removeFirst()]
                    var right: [Int] = []
                    var grew = true
                    while grew {
                        grew = false
                        for i in after where left.contains(where: { overlaps($0, i, axis) }) {
                            right.append(i); grew = true
                        }
                        after.removeAll { right.contains($0) }
                        for i in before where right.contains(where: { overlaps($0, i, axis) }) {
                            left.append(i); grew = true
                        }
                        before.removeAll { left.contains($0) }
                    }
                    let all = left + right
                    result.append(ZoneDivider(
                        axis: axis, position: position,
                        start: all.map { zones[$0].from(axis) }.min()!,
                        end: all.map { zones[$0].to(axis) }.max()!,
                        before: left, after: right))
                }
            }
        }
        return result
    }

    private func overlaps(_ a: Int, _ b: Int, _ axis: Axis2D) -> Bool {
        min(zones[a].to(axis), zones[b].to(axis)) - max(zones[a].from(axis), zones[b].from(axis)) > tolerance
    }

    @discardableResult
    public mutating func move(_ divider: ZoneDivider, to position: Double) -> Double {
        let lower = divider.before.map { zones[$0].low(divider.axis) + ZoneLayout.minSize }.max() ?? 0
        let upper = divider.after.map { zones[$0].high(divider.axis) - ZoneLayout.minSize }.min() ?? 1
        guard lower <= upper else { return divider.position }
        let clamped = min(max(position, lower), upper)
        for i in divider.before { zones[i].setHigh(divider.axis, clamped) }
        for i in divider.after { zones[i].setLow(divider.axis, clamped) }
        return clamped
    }
}
