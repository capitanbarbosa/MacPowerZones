import XCTest
@testable import MacPowerZonesCore

final class ZonesTests: XCTestCase {
    private func assertTiles(_ layout: ZoneLayout, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(layout.zones.reduce(0) { $0 + $1.area }, 1, accuracy: 1e-9, file: file, line: line)
    }

    func testTemplatesCoverTheScreen() {
        for layout in [ZoneLayout.columns(3), .rows(2), .grid(columns: 3, rows: 2), .priority] {
            assertTiles(layout)
        }
        XCTAssertEqual(ZoneLayout.grid(columns: 3, rows: 2).zones.count, 6)
        XCTAssertEqual(ZoneLayout.priority.zones.map(\.w), [0.25, 0.5, 0.25])
    }

    func testHitTesting() {
        let layout = ZoneLayout.columns(2)
        XCTAssertEqual(layout.zoneIndex(atX: 0.25, y: 0.5), 0)
        XCTAssertEqual(layout.zoneIndex(atX: 0.75, y: 0.5), 1)
        XCTAssertEqual(layout.zoneIndex(atX: 1, y: 1), 1)
        XCTAssertNil(layout.zoneIndex(atX: 1.2, y: 0.5))
    }

    func testTheTopmostZoneUnderThePointerWins() {
        let big = FracRect(x: 0, y: 0, w: 1, h: 1)
        let small = FracRect(x: 0.4, y: 0.4, w: 0.2, h: 0.2)
        let smallOnTop = ZoneLayout(zones: [big, small])
        XCTAssertEqual(smallOnTop.zoneIndex(atX: 0.5, y: 0.5), 1)
        XCTAssertEqual(smallOnTop.zoneIndex(atX: 0.1, y: 0.1), 0)
        XCTAssertEqual(smallOnTop.zoneIndices(atX: 0.5, y: 0.5), [1, 0])

        let bigOnTop = ZoneLayout(zones: [small, big])
        XCTAssertEqual(bigOnTop.zoneIndex(atX: 0.5, y: 0.5), 1)
        XCTAssertEqual(bigOnTop.zoneIndices(atX: 0.1, y: 0.1), [1])
    }
}
