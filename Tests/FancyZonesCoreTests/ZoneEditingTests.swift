import XCTest
@testable import FancyZonesCore

final class ZoneEditingTests: XCTestCase {
    func testSplit() {
        var layout = ZoneLayout.columns(1)
        XCTAssertTrue(layout.split(0, .vertical, at: 0.5))
        XCTAssertEqual(layout, ZoneLayout.columns(2))
        XCTAssertTrue(layout.split(1, .horizontal, at: 0.5))
        XCTAssertEqual(layout.zones.count, 3)
    }

    func testSplitRefusesTinyZones() {
        var layout = ZoneLayout.columns(1)
        XCTAssertFalse(layout.split(0, .vertical, at: 0.01))
        XCTAssertEqual(layout.zones.count, 1)
    }

    func testMergeOnlyWhenResultIsARectangle() {
        var layout = ZoneLayout.grid(columns: 2, rows: 2)
        XCTAssertFalse(layout.merge(0, 3), "diagonal zones")
        XCTAssertTrue(layout.merge(0, 1))
        XCTAssertEqual(layout.zones.first, FracRect(x: 0, y: 0, w: 1, h: 0.5))
        XCTAssertEqual(layout.zones.count, 3)
    }

    func testGridDividersMoveIndependently() {
        let vertical = ZoneLayout.grid(columns: 2, rows: 2).dividers().filter { $0.axis == .vertical }
        XCTAssertEqual(vertical.count, 2)
    }

    func testTallZoneSharesOneDivider() {
        var layout = ZoneLayout.columns(2)
        _ = layout.split(1, .horizontal, at: 0.5)
        let vertical = layout.dividers().filter { $0.axis == .vertical }
        XCTAssertEqual(vertical.count, 1)
        XCTAssertEqual(vertical[0].after.count, 2)
    }

    func testMoveResizesBothSidesAndClamps() {
        var layout = ZoneLayout.columns(2)
        let divider = layout.dividers()[0]
        XCTAssertEqual(layout.move(divider, to: 0.7), 0.7, accuracy: 1e-9)
        XCTAssertEqual(layout.zones[0].w, 0.7, accuracy: 1e-9)
        XCTAssertEqual(layout.zones[1].x, 0.7, accuracy: 1e-9)
        XCTAssertEqual(layout.zones[1].w, 0.3, accuracy: 1e-9)
        XCTAssertEqual(layout.move(layout.dividers()[0], to: 2), 1 - ZoneLayout.minSize, accuracy: 1e-9)
    }
}
