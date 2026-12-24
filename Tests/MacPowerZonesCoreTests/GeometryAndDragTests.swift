import XCTest
import CoreGraphics
@testable import MacPowerZonesCore

final class GeometryTests: XCTestCase {
    let visible = CGRect(x: 100, y: 50, width: 1000, height: 800)

    func testGapIsEvenAtEdgesAndBetweenZones() {
        let zones = ZoneLayout.columns(2).zones
        let left = Geometry.frame(of: zones[0], in: visible, gap: 10)
        let right = Geometry.frame(of: zones[1], in: visible, gap: 10)
        XCTAssertEqual(left, CGRect(x: 110, y: 60, width: 485, height: 780))
        XCTAssertEqual(right.minX - left.maxX, 10, accuracy: 1e-9)
        XCTAssertEqual(visible.maxX - right.maxX, 10, accuracy: 1e-9)
    }

    func testFlipIsItsOwnInverse() {
        let rect = CGRect(x: -200, y: -100, width: 300, height: 400)
        let flipped = Geometry.flip(rect, primaryHeight: 900)
        XCTAssertEqual(flipped, CGRect(x: -200, y: 600, width: 300, height: 400))
        XCTAssertEqual(Geometry.flip(flipped, primaryHeight: 900), rect)
        XCTAssertEqual(Geometry.flip(CGPoint(x: 5, y: 0), primaryHeight: 900), CGPoint(x: 5, y: 900))
    }
}

final class DragTrackerTests: XCTestCase {
    let start = CGRect(x: 10, y: 10, width: 500, height: 400)

    func testZonesNeedBothMovementAndShift() {
        var drag = DragTracker(startFrame: start)
        drag.shiftHeld = true
        drag.observe(frame: start)
        XCTAssertFalse(drag.showsZones, "window has not moved")
        drag.observe(frame: start.offsetBy(dx: 20, dy: 0))
        XCTAssertTrue(drag.showsZones)
        drag.shiftHeld = false
        XCTAssertFalse(drag.showsZones)
    }

    func testResizingIsNotMoving() {
        var drag = DragTracker(startFrame: start)
        drag.shiftHeld = true
        drag.observe(frame: CGRect(x: 0, y: 10, width: 510, height: 400))
        XCTAssertFalse(drag.isMoving)
        XCTAssertTrue(drag.isResizing)
    }

    func testCancelLastsForTheRestOfTheDrag() {
        var drag = DragTracker(startFrame: start)
        drag.observe(frame: start.offsetBy(dx: 20, dy: 0))
        drag.cancel()
        drag.shiftHeld = true
        XCTAssertFalse(drag.showsZones)
    }
}
