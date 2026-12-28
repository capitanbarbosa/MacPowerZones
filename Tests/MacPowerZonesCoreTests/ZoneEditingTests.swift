import XCTest
@testable import MacPowerZonesCore

final class ZoneEditingTests: XCTestCase {
    let zone = FracRect(x: 0.2, y: 0.2, w: 0.3, h: 0.3)

    private func assertEqual(_ a: FracRect, _ b: FracRect, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: 1e-9, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: 1e-9, file: file, line: line)
        XCTAssertEqual(a.w, b.w, accuracy: 1e-9, file: file, line: line)
        XCTAssertEqual(a.h, b.h, accuracy: 1e-9, file: file, line: line)
    }

    func testAddZoneAddsACentredZoneAndReturnsItsIndex() {
        var layout = ZoneLayout.columns(2)
        XCTAssertEqual(layout.addZone(), 2)
        assertEqual(layout.zones[2], FracRect(x: 0.35, y: 0.35, w: 0.3, h: 0.3))
    }

    func testRemoveZoneKeepsAtLeastOne() {
        var layout = ZoneLayout.columns(2)
        XCTAssertTrue(layout.removeZone(0))
        XCTAssertFalse(layout.removeZone(0))
        XCTAssertEqual(layout.zones.count, 1)
    }

    func testReorderChangesStackingOrder() {
        let a = FracRect(x: 0, y: 0, w: 0.2, h: 0.2)
        let b = FracRect(x: 0.1, y: 0.1, w: 0.2, h: 0.2)
        let c = FracRect(x: 0.2, y: 0.2, w: 0.2, h: 0.2)
        var layout = ZoneLayout(zones: [a, b, c])
        XCTAssertEqual(layout.reorder(0, to: 2), 2)
        XCTAssertEqual(layout.zones, [b, c, a])
        XCTAssertEqual(layout.reorder(1, to: -5), 0, "clamped to the bottom")
        XCTAssertEqual(layout.zones, [c, b, a])
        XCTAssertEqual(layout.reorder(2, to: 9), 2, "clamped to the top")
        XCTAssertEqual(layout.zones, [c, b, a])
    }

    func testMoveIsClampedToTheScreen() {
        assertEqual(zone.dragged(.all, dx: 5, dy: -5), FracRect(x: 0.7, y: 0, w: 0.3, h: 0.3))
        assertEqual(zone.dragged(.all, dx: 0.1, dy: 0.1), FracRect(x: 0.3, y: 0.3, w: 0.3, h: 0.3))
    }

    func testResizeFromACorner() {
        assertEqual(zone.dragged([.right, .bottom], dx: 0.1, dy: 0.2), FracRect(x: 0.2, y: 0.2, w: 0.4, h: 0.5))
        assertEqual(zone.dragged([.left, .top], dx: -0.1, dy: -0.1), FracRect(x: 0.1, y: 0.1, w: 0.4, h: 0.4))
    }

    func testResizeHasAMinimumSizeAndStaysOnScreen() {
        let min = ZoneLayout.minSize
        XCTAssertEqual(zone.dragged(.right, dx: -1).w, min, accuracy: 1e-9)
        let shrunk = zone.dragged(.left, dx: 5)
        XCTAssertEqual(shrunk.w, min, accuracy: 1e-9)
        XCTAssertEqual(shrunk.maxX, 0.5, accuracy: 1e-9)
        XCTAssertEqual(zone.dragged(.left, dx: -5).x, 0, accuracy: 1e-9)
        XCTAssertEqual(zone.dragged(.bottom, dy: 5).maxY, 1, accuracy: 1e-9)
    }

    func testResizeSnapsToANeighbourEdge() {
        let other = FracRect(x: 0.6, y: 0, w: 0.3, h: 0.3)
        let snapped = zone.dragged(.right, dx: 0.095, others: [other], snapX: 0.02)
        XCTAssertEqual(snapped.maxX, 0.6, accuracy: 1e-9)
    }

    func testMoveSnapsEitherEdge() {
        let other = FracRect(x: 0.6, y: 0, w: 0.3, h: 0.3)
        let snapped = zone.dragged(.all, dx: 0.098, others: [other], snapX: 0.02)
        XCTAssertEqual(snapped.maxX, 0.6, accuracy: 1e-9)
        XCTAssertEqual(snapped.w, 0.3, accuracy: 1e-9)
    }

    func testNoSnapWhenFarAway() {
        let other = FracRect(x: 0.6, y: 0, w: 0.3, h: 0.3)
        XCTAssertEqual(zone.dragged(.right, dx: 0.05, others: [other], snapX: 0.02).maxX, 0.55, accuracy: 1e-9)
    }

    func testSharedEdgeResizeInTwoColumns() {
        let layout = ZoneLayout.columns(2)
        let resized = layout.resizingShared(index: 0, edges: .right, dx: 0.2)
        assertEqual(resized.zones[0], FracRect(x: 0, y: 0, w: 0.7, h: 1))
        assertEqual(resized.zones[1], FracRect(x: 0.7, y: 0, w: 0.3, h: 1))
    }

    func testSharedEdgeResizeInThreeColumnsOnlyMovesAdjacent() {
        let layout = ZoneLayout.columns(3)
        let resized = layout.resizingShared(index: 0, edges: .right, dx: 0.1)
        XCTAssertEqual(resized.zones[0].w, 1.0 / 3.0 + 0.1, accuracy: 1e-9)
        XCTAssertEqual(resized.zones[1].x, 1.0 / 3.0 + 0.1, accuracy: 1e-9)
        XCTAssertEqual(resized.zones[1].w, 1.0 / 3.0 - 0.1, accuracy: 1e-9)
        assertEqual(resized.zones[2], layout.zones[2])
    }

    func testSharedEdgeResizeVerticalAndCornerInGrid() {
        let grid = ZoneLayout.grid(columns: 2, rows: 2)
        // Drag bottom-right corner of top-left zone (index 0)
        let resized = grid.resizingShared(index: 0, edges: [.right, .bottom], dx: 0.1, dy: 0.1)
        assertEqual(resized.zones[0], FracRect(x: 0, y: 0, w: 0.6, h: 0.6))
        assertEqual(resized.zones[1], FracRect(x: 0.6, y: 0, w: 0.4, h: 0.5))
        assertEqual(resized.zones[2], FracRect(x: 0, y: 0.6, w: 0.5, h: 0.4))
        assertEqual(resized.zones[3], grid.zones[3])
    }

    func testSharedEdgeResizeClampsNeighborToMinSize() {
        let layout = ZoneLayout.columns(2)
        let resized = layout.resizingShared(index: 0, edges: .right, dx: 0.9)
        XCTAssertEqual(resized.zones[1].w, ZoneLayout.minSize, accuracy: 1e-9)
        XCTAssertEqual(resized.zones[0].w, 1.0 - ZoneLayout.minSize, accuracy: 1e-9)
    }

    func testSharedEdgeResizeClampsDraggedZoneToMinSize() {
        let layout = ZoneLayout.columns(2)
        let resized = layout.resizingShared(index: 1, edges: .left, dx: 0.9)
        XCTAssertEqual(resized.zones[1].w, ZoneLayout.minSize, accuracy: 1e-9)
        XCTAssertEqual(resized.zones[0].w, 1.0 - ZoneLayout.minSize, accuracy: 1e-9)
    }
}
