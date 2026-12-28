import Foundation
import CoreGraphics

/// Identifies a window frame for pure-geometry linked resize calculations.
public struct WindowSnapshot: Equatable {
    public let id: Int
    public let frame: CGRect

    public init(id: Int, frame: CGRect) {
        self.id = id
        self.frame = frame
    }
}

/// Geometry helpers for resizing neighboring windows together when a shared edge is dragged.
/// All coordinates are in Accessibility screen space (y down).
public enum LinkedResize {
    /// Determines which edge(s) moved between `start` and `current` beyond `threshold` pixels.
    public static func movedEdges(from start: CGRect, to current: CGRect, threshold: CGFloat = 1.0) -> Edges {
        var edges: Edges = []
        if abs(current.minX - start.minX) > threshold { edges.insert(.left) }
        if abs(current.maxX - start.maxX) > threshold { edges.insert(.right) }
        if abs(current.minY - start.minY) > threshold { edges.insert(.top) }
        if abs(current.maxY - start.maxY) > threshold { edges.insert(.bottom) }
        return edges
    }

    /// Finds windows whose opposite edge sits adjacent to `active`'s `edge` (accounting for `gap`)
    /// within `tolerance` pixels and shares perpendicular overlap.
    public static func linkedNeighbors(
        for active: CGRect,
        edge: Edges,
        among others: [WindowSnapshot],
        gap: Double,
        tolerance: Double = 8.0
    ) -> [WindowSnapshot] {
        guard !edge.isEmpty, edge != .all else { return [] }
        let g = CGFloat(gap)
        let tol = CGFloat(tolerance)
        var seen = Set<Int>()
        var result: [WindowSnapshot] = []

        func append(_ snap: WindowSnapshot) {
            if seen.insert(snap.id).inserted { result.append(snap) }
        }

        func overlaps(_ aMin: CGFloat, _ aMax: CGFloat, _ bMin: CGFloat, _ bMax: CGFloat) -> Bool {
            min(aMax, bMax) - max(aMin, bMin) > tol
        }

        for other in others {
            let f = other.frame
            if edge.contains(.right),
               abs(f.minX - (active.maxX + g)) <= tol,
               overlaps(active.minY, active.maxY, f.minY, f.maxY) {
                append(other)
            }
            if edge.contains(.left),
               abs(f.maxX - (active.minX - g)) <= tol,
               overlaps(active.minY, active.maxY, f.minY, f.maxY) {
                append(other)
            }
            if edge.contains(.bottom),
               abs(f.minY - (active.maxY + g)) <= tol,
               overlaps(active.minX, active.maxX, f.minX, f.maxX) {
                append(other)
            }
            if edge.contains(.top),
               abs(f.maxY - (active.minY - g)) <= tol,
               overlaps(active.minX, active.maxX, f.minX, f.maxX) {
                append(other)
            }
        }
        return result
    }

    /// Computes updated frames for linked neighbor windows relative to the active window's drag,
    /// preserving the shared `gap` and enforcing `minSize` on each neighbor.
    public static func computeFrames(
        activeStart: CGRect,
        activeCurrent: CGRect,
        neighbors: [WindowSnapshot],
        gap: Double,
        minSize: CGSize = CGSize(width: 200, height: 150),
        tolerance: Double = 8.0
    ) -> [Int: CGRect] {
        let edges = movedEdges(from: activeStart, to: activeCurrent)
        guard !edges.isEmpty else { return [:] }
        let g = CGFloat(gap)
        let tol = CGFloat(tolerance)
        var updates: [Int: CGRect] = [:]

        func overlaps(_ aMin: CGFloat, _ aMax: CGFloat, _ bMin: CGFloat, _ bMax: CGFloat) -> Bool {
            min(aMax, bMax) - max(aMin, bMin) > tol
        }

        for n in neighbors {
            let start = n.frame
            var left = start.minX
            var right = start.maxX
            var top = start.minY
            var bottom = start.maxY
            var changed = false

            if edges.contains(.right),
               abs(start.minX - (activeStart.maxX + g)) <= tol,
               overlaps(activeStart.minY, activeStart.maxY, start.minY, start.maxY) {
                left = min(activeCurrent.maxX + g, right - minSize.width)
                changed = true
            }
            if edges.contains(.left),
               abs(start.maxX - (activeStart.minX - g)) <= tol,
               overlaps(activeStart.minY, activeStart.maxY, start.minY, start.maxY) {
                right = max(activeCurrent.minX - g, left + minSize.width)
                changed = true
            }
            if edges.contains(.bottom),
               abs(start.minY - (activeStart.maxY + g)) <= tol,
               overlaps(activeStart.minX, activeStart.maxX, start.minX, start.maxX) {
                top = min(activeCurrent.maxY + g, bottom - minSize.height)
                changed = true
            }
            if edges.contains(.top),
               abs(start.maxY - (activeStart.minY - g)) <= tol,
               overlaps(activeStart.minX, activeStart.maxX, start.minX, start.maxX) {
                bottom = max(activeCurrent.minY - g, top + minSize.height)
                changed = true
            }

            if changed {
                let newFrame = CGRect(x: left, y: top, width: right - left, height: bottom - top)
                if abs(newFrame.minX - start.minX) > 0.5 || abs(newFrame.minY - start.minY) > 0.5
                    || abs(newFrame.width - start.width) > 0.5 || abs(newFrame.height - start.height) > 0.5 {
                    updates[n.id] = newFrame
                }
            }
        }
        return updates
    }
}
