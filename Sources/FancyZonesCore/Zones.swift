import Foundation

public struct FracRect: Codable, Equatable {
    public var x, y, w, h: Double
    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x; self.y = y; self.w = w; self.h = h
    }
    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + w }
    public var maxY: Double { y + h }
    public var area: Double { w * h }
}

public struct ZoneLayout: Codable, Equatable {
    public static let minSize = 0.05
    public var zones: [FracRect]
    public init(zones: [FracRect]) { self.zones = zones }

    public static func grid(columns: Int, rows: Int) -> ZoneLayout {
        let w = 1 / Double(columns), h = 1 / Double(rows)
        var zones: [FracRect] = []
        for row in 0..<rows {
            for column in 0..<columns {
                zones.append(FracRect(x: Double(column) * w, y: Double(row) * h, w: w, h: h))
            }
        }
        return ZoneLayout(zones: zones)
    }

    public static func columns(_ count: Int) -> ZoneLayout { grid(columns: count, rows: 1) }
    public static func rows(_ count: Int) -> ZoneLayout { grid(columns: 1, rows: count) }

    public static let priority = ZoneLayout(zones: [
        FracRect(x: 0, y: 0, w: 0.25, h: 1),
        FracRect(x: 0.25, y: 0, w: 0.5, h: 1),
        FracRect(x: 0.75, y: 0, w: 0.25, h: 1),
    ])

    /// The zone under a point. Where zones overlap, the smallest one wins,
    /// so a small zone drawn on top of a large one can still be reached.
    public func zoneIndex(atX x: Double, y: Double) -> Int? {
        let slack = 1e-9
        var best: Int?
        for (index, zone) in zones.enumerated()
        where x >= zone.minX - slack && x <= zone.maxX + slack
            && y >= zone.minY - slack && y <= zone.maxY + slack {
            if best == nil || zone.area < zones[best!].area - 1e-12 { best = index }
        }
        return best
    }
}
