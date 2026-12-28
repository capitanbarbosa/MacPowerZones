import XCTest
import CoreGraphics
@testable import MacPowerZonesCore

final class LinkedResizeTests: XCTestCase {
    private func assertEqual(_ a: CGRect, _ b: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.minX, b.minX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(a.minY, b.minY, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(a.width, b.width, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(a.height, b.height, accuracy: 0.5, file: file, line: line)
    }

    func testMovedEdgesDetectsResizeSides() {
        let start = CGRect(x: 100, y: 100, width: 500, height: 400)
        XCTAssertEqual(LinkedResize.movedEdges(from: start, to: CGRect(x: 100, y: 100, width: 600, height: 400)), [.right])
        XCTAssertEqual(LinkedResize.movedEdges(from: start, to: CGRect(x: 50, y: 100, width: 550, height: 400)), [.left])
        XCTAssertEqual(LinkedResize.movedEdges(from: start, to: CGRect(x: 100, y: 100, width: 600, height: 500)), [.right, .bottom])
        XCTAssertEqual(LinkedResize.movedEdges(from: start, to: start), [])
    }

    func testHorizontalRightResizeUpdatesRightNeighborWithGap() {
        let leftStart = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        let rightStart = WindowSnapshot(id: 2, frame: CGRect(x: 2568, y: 0, width: 872, height: 1440))
        let leftNow = CGRect(x: 0, y: 0, width: 2400, height: 1440)

        let updates = LinkedResize.computeFrames(
            activeStart: leftStart,
            activeCurrent: leftNow,
            neighbors: [rightStart],
            gap: 8
        )
        XCTAssertEqual(updates.count, 1)
        assertEqual(updates[2]!, CGRect(x: 2408, y: 0, width: 1032, height: 1440))
    }

    func testHorizontalLeftResizeUpdatesLeftNeighborZeroGap() {
        let leftStart = WindowSnapshot(id: 1, frame: CGRect(x: 0, y: 0, width: 1000, height: 800))
        let rightStart = CGRect(x: 1000, y: 0, width: 1000, height: 800)
        let rightNow = CGRect(x: 1200, y: 0, width: 800, height: 800)

        let updates = LinkedResize.computeFrames(
            activeStart: rightStart,
            activeCurrent: rightNow,
            neighbors: [leftStart],
            gap: 0
        )
        assertEqual(updates[1]!, CGRect(x: 0, y: 0, width: 1200, height: 800))
    }

    func testEnforcesNeighborMinSize() {
        let leftStart = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let rightStart = WindowSnapshot(id: 2, frame: CGRect(x: 1000, y: 0, width: 400, height: 800))
        let leftNow = CGRect(x: 0, y: 0, width: 1350, height: 800)

        let updates = LinkedResize.computeFrames(
            activeStart: leftStart,
            activeCurrent: leftNow,
            neighbors: [rightStart],
            gap: 0,
            minSize: CGSize(width: 200, height: 150)
        )
        assertEqual(updates[2]!, CGRect(x: 1200, y: 0, width: 200, height: 800))
    }

    func testIgnoresNonAdjacentAndNonOverlappingWindows() {
        let leftStart = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let farAway = WindowSnapshot(id: 2, frame: CGRect(x: 1200, y: 0, width: 400, height: 500))
        let belowNoOverlap = WindowSnapshot(id: 3, frame: CGRect(x: 1000, y: 600, width: 400, height: 400))

        let found = LinkedResize.linkedNeighbors(
            for: leftStart,
            edge: .right,
            among: [farAway, belowNoOverlap],
            gap: 0
        )
        XCTAssertTrue(found.isEmpty)
    }

    func testVerticalResizeUpdatesBottomNeighbor() {
        let topStart = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let bottomStart = WindowSnapshot(id: 4, frame: CGRect(x: 0, y: 508, width: 1000, height: 492))
        let topNow = CGRect(x: 0, y: 0, width: 1000, height: 600)

        let updates = LinkedResize.computeFrames(
            activeStart: topStart,
            activeCurrent: topNow,
            neighbors: [bottomStart],
            gap: 8
        )
        assertEqual(updates[4]!, CGRect(x: 0, y: 608, width: 1000, height: 392))
    }
}
