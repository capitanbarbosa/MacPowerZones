# Mac Power Zones Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A macOS menu bar app where Shift-dragging a window snaps it into a zone, with a visual zone editor and a layout per display.

**Architecture:** A pure Swift library (`MacPowerZonesCore`) holds zone geometry, editing, drag rules and storage, and is unit tested. A thin AppKit executable (`MacPowerZones`) does the system work: global mouse monitors, Accessibility window moves, overlay panels, the editor and the menu bar item.

**Tech Stack:** Swift 5.9 package, AppKit, SwiftUI (editor toolbar), Accessibility API, ServiceManagement, XCTest. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-mac-power-zones-design.md`

> **Superseded in part:** after Task 7 the editor was changed to freeform, overlapping zones. The grid-only `merge`, `dividers` and `move` code in Tasks 2 and 6 no longer exists; see the spec and the git history.

## Global Constraints

- Minimum macOS 14 in `Package.swift` and `Info.plist`; the target machine runs macOS 26 on Apple silicon.
- Bundle identifier: `com.wiz.macpowerzones`.
- Signing identity: `ActiveMenuBar Local Development`, the self-signed certificate already in the login keychain. This keeps the Accessibility grant across rebuilds.
- All commands run from `/Users/wiz/coding/mac-power-zones`.
- Zone rectangles are fractions (0 to 1) of a display's visible frame, origin top-left.
- All screen coordinates passed between units use the Accessibility system: origin at the top-left of the primary display, y downwards.

## File Structure

```
Package.swift, Makefile, Info.plist, .gitignore, README.md
Sources/MacPowerZonesCore/
  Zones.swift          FracRect, ZoneLayout, templates, hit testing
  ZoneEditing.swift    split, merge, dividers
  Geometry.swift       zone to screen frame, coordinate flip
  DragTracker.swift    when a drag should show zones
  LayoutStore.swift    Config, load, save
Sources/MacPowerZones/
  main.swift
  Displays.swift       display list and UUIDs
  WindowController.swift  Accessibility calls
  Overlay.swift        zone panels
  DragMonitor.swift    global events to snapping
  Editor.swift         editor window, canvas, toolbar
  AppDelegate.swift    menu bar, permission, login item
Tests/MacPowerZonesCoreTests/
```

---

### Task 1: Package and zone model

**Interfaces:**
- Produces: `FracRect(x:y:w:h:)` with `minX/minY/maxX/maxY/area`; `ZoneLayout(zones:)`, `ZoneLayout.columns(_:)`, `.rows(_:)`, `.grid(columns:rows:)`, `.priority`, `ZoneLayout.zoneIndex(atX:y:) -> Int?`; `ZoneLayout.minSize`.

- [ ] **Step 1: Create the package**

**File `Package.swift`:**
```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacPowerZones",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MacPowerZonesCore"),
        .executableTarget(name: "MacPowerZones", dependencies: ["MacPowerZonesCore"]),
        .testTarget(name: "MacPowerZonesCoreTests", dependencies: ["MacPowerZonesCore"]),
    ]
)
```

**File `.gitignore`:**
```
.build/
*.app/
.DS_Store
```

**File `Sources/MacPowerZones/main.swift`** (temporary stub, replaced in Task 7):
```swift
print("MacPowerZones")
```

Run: `git init`

- [ ] **Step 2: Write the failing test**

**File `Tests/MacPowerZonesCoreTests/ZonesTests.swift`:**
```swift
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
}
```

- [ ] **Step 3: Run it to verify it fails**

Run: `swift test`
Expected: FAIL, `cannot find 'ZoneLayout' in scope` (or "no source files" for `MacPowerZonesCore`).

- [ ] **Step 4: Implement**

**File `Sources/MacPowerZonesCore/Zones.swift`:**
```swift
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

    public func zoneIndex(atX x: Double, y: Double) -> Int? {
        let slack = 1e-9
        return zones.firstIndex {
            x >= $0.minX - slack && x <= $0.maxX + slack && y >= $0.minY - slack && y <= $0.maxY + slack
        }
    }
}
```

- [ ] **Step 5: Run tests, then commit**

Run: `swift test`
Expected: PASS, 2 tests.

```bash
git add -A && git commit -m "feat: zone model and templates"
```

---

### Task 2: Zone editing

**Interfaces:**
- Consumes: `FracRect`, `ZoneLayout` from Task 1.
- Produces: `Axis2D { vertical, horizontal }` (the direction of the divider line); `ZoneDivider(axis:position:start:end:before:after:)`; `ZoneLayout.split(_:_:at:) -> Bool`, `ZoneLayout.merge(_:_:) -> Bool`, `ZoneLayout.dividers() -> [ZoneDivider]`, `ZoneLayout.move(_:to:) -> Double` (returns the clamped position).

- [ ] **Step 1: Write the failing test**

**File `Tests/MacPowerZonesCoreTests/ZoneEditingTests.swift`:**
```swift
import XCTest
@testable import MacPowerZonesCore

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
```

- [ ] **Step 2: Run it to verify it fails**

Run: `swift test`
Expected: FAIL, `value of type 'ZoneLayout' has no member 'split'`.

- [ ] **Step 3: Implement**

**File `Sources/MacPowerZonesCore/ZoneEditing.swift`:**
```swift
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
```

- [ ] **Step 4: Run tests, then commit**

Run: `swift test`
Expected: PASS, 8 tests.

```bash
git add -A && git commit -m "feat: split, merge and resize zones"
```

---

### Task 3: Screen geometry and drag rules

**Interfaces:**
- Consumes: `FracRect`.
- Produces: `Geometry.frame(of:in:gap:) -> CGRect`, `Geometry.flip(_ rect:primaryHeight:)`, `Geometry.flip(_ point:primaryHeight:)`; `DragTracker(startFrame:)` with `observe(frame:)`, `shiftHeld`, `cancel()`, `isMoving`, `showsZones`.

- [ ] **Step 1: Write the failing test**

**File `Tests/MacPowerZonesCoreTests/GeometryAndDragTests.swift`:**
```swift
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
    }

    func testCancelLastsForTheRestOfTheDrag() {
        var drag = DragTracker(startFrame: start)
        drag.observe(frame: start.offsetBy(dx: 20, dy: 0))
        drag.cancel()
        drag.shiftHeld = true
        XCTAssertFalse(drag.showsZones)
    }
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `swift test`
Expected: FAIL, `cannot find 'Geometry' in scope`.

- [ ] **Step 3: Implement**

**File `Sources/MacPowerZonesCore/Geometry.swift`:**
```swift
import Foundation
import CoreGraphics

public enum Geometry {
    /// Screen frame of a zone. Screen edges get the full gap, shared edges half each.
    public static func frame(of zone: FracRect, in visible: CGRect, gap: Double) -> CGRect {
        func inset(atEdge: Bool) -> Double { atEdge ? gap : gap / 2 }
        let left = visible.minX + zone.minX * visible.width + inset(atEdge: zone.minX < 1e-6)
        let right = visible.minX + zone.maxX * visible.width - inset(atEdge: zone.maxX > 1 - 1e-6)
        let top = visible.minY + zone.minY * visible.height + inset(atEdge: zone.minY < 1e-6)
        let bottom = visible.minY + zone.maxY * visible.height - inset(atEdge: zone.maxY > 1 - 1e-6)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Converts between AppKit (y up) and Accessibility (y down) screen coordinates.
    public static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public static func flip(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}
```

**File `Sources/MacPowerZonesCore/DragTracker.swift`:**
```swift
import Foundation
import CoreGraphics

/// Decides whether a mouse drag is a window move that should show zones.
public struct DragTracker {
    public let startFrame: CGRect
    public var shiftHeld = false
    public private(set) var isMoving = false
    private var cancelled = false

    public init(startFrame: CGRect) { self.startFrame = startFrame }

    /// A move changes the origin and keeps the size; a resize changes the size.
    public mutating func observe(frame: CGRect) {
        guard !isMoving else { return }
        let moved = abs(frame.minX - startFrame.minX) > 1 || abs(frame.minY - startFrame.minY) > 1
        let sameSize = abs(frame.width - startFrame.width) <= 1 && abs(frame.height - startFrame.height) <= 1
        isMoving = moved && sameSize
    }

    public mutating func cancel() { cancelled = true }

    public var showsZones: Bool { isMoving && shiftHeld && !cancelled }
}
```

- [ ] **Step 4: Run tests, then commit**

Run: `swift test`
Expected: PASS, 13 tests.

```bash
git add -A && git commit -m "feat: screen geometry and drag rules"
```

---

### Task 4: Layout storage

**Interfaces:**
- Produces: `Config(version:gap:layouts:)`, `Config.layout(for:) -> ZoneLayout` (three columns when unknown); `LayoutStore(url:)`, `.load() -> Config`, `.save(_:) throws`, `LayoutStore.defaultURL`.

- [ ] **Step 1: Write the failing test**

**File `Tests/MacPowerZonesCoreTests/LayoutStoreTests.swift`:**
```swift
import XCTest
@testable import MacPowerZonesCore

final class LayoutStoreTests: XCTestCase {
    var directory: URL!
    var url: URL { directory.appendingPathComponent("layouts.json") }

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    func testMissingFileGivesDefaults() {
        let config = LayoutStore(url: url).load()
        XCTAssertEqual(config.gap, 8)
        XCTAssertEqual(config.layout(for: "new display"), ZoneLayout.columns(3))
    }

    func testRoundTrip() throws {
        let store = LayoutStore(url: url)
        var config = Config()
        config.gap = 12
        config.layouts["A"] = .priority
        try store.save(config)
        XCTAssertEqual(store.load(), config)
    }

    func testDamagedFileIsBackedUp() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        XCTAssertEqual(LayoutStore(url: url).load(), Config())
        let backup = directory.appendingPathComponent("layouts.json.bak")
        XCTAssertEqual(try String(contentsOf: backup, encoding: .utf8), "not json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `swift test`
Expected: FAIL, `cannot find 'LayoutStore' in scope`.

- [ ] **Step 3: Implement**

**File `Sources/MacPowerZonesCore/LayoutStore.swift`:**
```swift
import Foundation

public struct Config: Codable, Equatable {
    public static let currentVersion = 1
    public var version = Config.currentVersion
    public var gap = 8.0
    public var layouts: [String: ZoneLayout] = [:]
    public init() {}

    public func layout(for displayID: String) -> ZoneLayout {
        layouts[displayID] ?? .columns(3)
    }
}

public struct LayoutStore {
    public let url: URL
    public init(url: URL) { self.url = url }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MacPowerZones/layouts.json")
    }

    public func load() -> Config {
        guard let data = try? Data(contentsOf: url) else { return Config() }
        if let config = try? JSONDecoder().decode(Config.self, from: data),
           config.version == Config.currentVersion,
           config.layouts.values.allSatisfy({ !$0.zones.isEmpty }) {
            return config
        }
        let backup = url.appendingPathExtension("bak")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.moveItem(at: url, to: backup)
        return Config()
    }

    public func save(_ config: Config) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }
}
```

- [ ] **Step 4: Run tests, then commit**

Run: `swift test`
Expected: PASS, 16 tests.

```bash
git add -A && git commit -m "feat: save and load layouts per display"
```

---

### Task 5: Displays, windows, overlay and snapping

**Interfaces:**
- Consumes: `Config`, `ZoneLayout.zoneIndex`, `Geometry`, `DragTracker`.
- Produces: `Display { id, name, frame, visible }`, `Display.all()`, `Display.primaryHeight`; `WindowController.window(at:)`, `.frame(of:)`, `.setFrame(_:of:)`; `Overlay.show(display:layout:gap:highlight:)`, `.hide()`; `DragMonitor(config: @escaping () -> Config)`, `.start()`, `.stop()`, `.cancelDrag()`.

- [ ] **Step 1: Display list**

**File `Sources/MacPowerZones/Displays.swift`:**
```swift
import AppKit
import MacPowerZonesCore

struct Display {
    let id: String
    let name: String
    /// Both in Accessibility coordinates.
    let frame: CGRect
    let visible: CGRect

    /// Height of the display whose origin is (0, 0), the pivot for coordinate flips.
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func all() -> [Display] {
        NSScreen.screens.compactMap { screen in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
            else { return nil }
            return Display(
                id: CFUUIDCreateString(nil, uuid) as String,
                name: screen.localizedName,
                frame: Geometry.flip(screen.frame, primaryHeight: primaryHeight),
                visible: Geometry.flip(screen.visibleFrame, primaryHeight: primaryHeight))
        }
    }
}
```

- [ ] **Step 2: Accessibility window access**

**File `Sources/MacPowerZones/WindowController.swift`:**
```swift
import ApplicationServices
import Foundation

enum WindowController {
    /// The movable window under a point, ignoring our own and full screen windows.
    static func window(at point: CGPoint) -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
              let element = hit else { return nil }

        let window: AXUIElement
        if string(element, kAXRoleAttribute) == kAXWindowRole {
            window = element
        } else if let value = attribute(element, kAXWindowAttribute),
                  CFGetTypeID(value) == AXUIElementGetTypeID() {
            window = value as! AXUIElement
        } else {
            return nil
        }

        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &settable)
        let fullScreen = (attribute(window, "AXFullScreen") as? Bool) ?? false
        guard pid != getpid(), settable.boolValue, !fullScreen else { return nil }
        return window
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = attribute(window, kAXPositionAttribute),
              let extent = attribute(window, kAXSizeAttribute),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// Position is set twice: some apps clamp the first move while the window is still its old size.
    static func setFrame(_ frame: CGRect, of window: AXUIElement) {
        var origin = frame.origin
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin),
              let extent = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }
}
```

- [ ] **Step 3: Overlay**

**File `Sources/MacPowerZones/Overlay.swift`:**
```swift
import AppKit
import MacPowerZonesCore

private final class ZonesView: NSView {
    var frames: [CGRect] = []
    var highlight: Int?
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        for (index, frame) in frames.enumerated() {
            let active = index == highlight
            let path = NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10)
            NSColor.controlAccentColor.withAlphaComponent(active ? 0.45 : 0.15).setFill()
            path.fill()
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = active ? 3 : 1.5
            path.stroke()
        }
    }
}

final class Overlay {
    private let view = ZonesView()
    private lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = view
        return panel
    }()

    func show(display: Display, layout: ZoneLayout, gap: Double, highlight: Int?) {
        panel.setFrame(Geometry.flip(display.visible, primaryHeight: Display.primaryHeight), display: false)
        view.frames = layout.zones.map {
            Geometry.frame(of: $0, in: display.visible, gap: gap)
                .offsetBy(dx: -display.visible.minX, dy: -display.visible.minY)
        }
        view.highlight = highlight
        view.needsDisplay = true
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}
```

- [ ] **Step 4: Drag monitor**

**File `Sources/MacPowerZones/DragMonitor.swift`:**
```swift
import AppKit
import MacPowerZonesCore

final class DragMonitor {
    private let config: () -> Config
    private let overlay = Overlay()
    private var monitor: Any?
    private var window: AXUIElement?
    private var drag: DragTracker?
    /// Frame the window gets if the mouse is released now.
    private var target: CGRect?

    init(config: @escaping () -> Config) { self.config = config }

    func start() {
        guard monitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .flagsChanged, .keyDown]
        monitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        reset()
    }

    func cancelDrag() {
        drag?.cancel()
        refresh()
    }

    private var mouse: CGPoint {
        Geometry.flip(NSEvent.mouseLocation, primaryHeight: Display.primaryHeight)
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            reset()
            guard let found = WindowController.window(at: mouse),
                  let frame = WindowController.frame(of: found) else { return }
            window = found
            drag = DragTracker(startFrame: frame)
        case .leftMouseDragged:
            guard let window, drag != nil else { return }
            if drag?.isMoving == false, let frame = WindowController.frame(of: window) {
                drag?.observe(frame: frame)
            }
            drag?.shiftHeld = event.modifierFlags.contains(.shift)
            refresh()
        case .flagsChanged:
            drag?.shiftHeld = event.modifierFlags.contains(.shift)
            refresh()
        case .keyDown:
            if event.keyCode == 53 { cancelDrag() }  // Escape
        case .leftMouseUp:
            if let window, let target {
                // Let the window server finish its own move first.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    WindowController.setFrame(target, of: window)
                }
            }
            reset()
        default:
            break
        }
    }

    private func refresh() {
        target = nil
        let point = mouse
        guard drag?.showsZones == true,
              let display = Display.all().first(where: { $0.frame.contains(point) }) else {
            overlay.hide()
            return
        }
        let current = config()
        let layout = current.layout(for: display.id)
        let index = layout.zoneIndex(
            atX: (point.x - display.visible.minX) / display.visible.width,
            y: (point.y - display.visible.minY) / display.visible.height)
        if let index {
            target = Geometry.frame(of: layout.zones[index], in: display.visible, gap: current.gap)
        }
        overlay.show(display: display, layout: layout, gap: current.gap, highlight: index)
    }

    private func reset() {
        window = nil
        drag = nil
        target = nil
        overlay.hide()
    }
}
```

- [ ] **Step 5: Build, then commit**

Run: `swift build`
Expected: `Build complete!`

```bash
git add -A && git commit -m "feat: shift-drag snapping"
```

---

### Task 6: Zone editor

**Interfaces:**
- Consumes: `ZoneLayout` editing from Task 2, `Geometry`, `Display`.
- Produces: `EditorController(display:layout:gap:onSave:onClose:)`, `.show()`, `.close()`; `onSave` is `(ZoneLayout, Double) -> Void`.

Click selects a zone, Shift-click adds a second one, dragging a line resizes.

- [ ] **Step 1: Editor**

**File `Sources/MacPowerZones/Editor.swift`:**
```swift
import AppKit
import SwiftUI
import MacPowerZonesCore

final class EditorModel: ObservableObject {
    @Published var layout: ZoneLayout
    @Published var gap: Double
    @Published var selection: [Int] = []

    init(layout: ZoneLayout, gap: Double) {
        self.layout = layout
        self.gap = gap
    }

    func apply(_ template: ZoneLayout) {
        layout = template
        selection = []
    }

    func split(_ axis: Axis2D) {
        guard selection.count == 1, layout.zones.indices.contains(selection[0]) else { return }
        let zone = layout.zones[selection[0]]
        let middle = axis == .vertical ? zone.x + zone.w / 2 : zone.y + zone.h / 2
        if layout.split(selection[0], axis, at: middle) { selection = [] } else { NSSound.beep() }
    }

    func merge() {
        guard selection.count == 2 else { return }
        if layout.merge(selection[0], selection[1]) { selection = [] } else { NSSound.beep() }
    }
}

private final class CanvasView: NSView {
    private let model: EditorModel
    private var dragging: ZoneDivider?

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.55).setFill()
        bounds.fill()
        for (index, zone) in model.layout.zones.enumerated() {
            let selected = model.selection.contains(index)
            let frame = Geometry.frame(of: zone, in: bounds, gap: max(model.gap, 2))
            let path = NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10)
            NSColor.controlAccentColor.withAlphaComponent(selected ? 0.6 : 0.25).setFill()
            path.fill()
            NSColor.white.setStroke()
            path.lineWidth = selected ? 3 : 1
            path.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let x = point.x / bounds.width, y = point.y / bounds.height
        let reach = max(model.gap, 12)
        dragging = model.layout.dividers().first { divider in
            let vertical = divider.axis == .vertical
            let across = vertical ? x : y, along = vertical ? y : x
            let length = vertical ? bounds.width : bounds.height
            return abs(across - divider.position) * length <= reach
                && along >= divider.start && along <= divider.end
        }
        guard dragging == nil, let index = model.layout.zoneIndex(atX: x, y: y) else { return }
        if event.modifierFlags.contains(.shift) {
            if let found = model.selection.firstIndex(of: index) {
                model.selection.remove(at: found)
            } else {
                model.selection = Array((model.selection + [index]).suffix(2))
            }
        } else {
            model.selection = [index]
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard var divider = dragging else { return }
        let point = convert(event.locationInWindow, from: nil)
        let position = divider.axis == .vertical ? point.x / bounds.width : point.y / bounds.height
        divider.position = model.layout.move(divider, to: position)
        dragging = divider
    }

    override func mouseUp(with event: NSEvent) { dragging = nil }
}

private struct Toolbar: View {
    @ObservedObject var model: EditorModel
    let save: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Menu("Template") {
                Button("2 columns") { model.apply(.columns(2)) }
                Button("3 columns") { model.apply(.columns(3)) }
                Button("2 rows") { model.apply(.rows(2)) }
                Button("2 × 2 grid") { model.apply(.grid(columns: 2, rows: 2)) }
                Button("Large centre") { model.apply(.priority) }
                Button("One zone") { model.apply(.columns(1)) }
            }
            .frame(width: 120)
            Button("Split left | right") { model.split(.vertical) }
                .disabled(model.selection.count != 1)
            Button("Split top / bottom") { model.split(.horizontal) }
                .disabled(model.selection.count != 1)
            Button("Merge") { model.merge() }
                .disabled(model.selection.count != 2)
            Text("Gap")
            Slider(value: $model.gap, in: 0...32, step: 2).frame(width: 120)
            Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
            Button("Save", action: save).keyboardShortcut(.defaultAction)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .fixedSize()
    }
}

private final class EditorWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

final class EditorController {
    private let display: Display
    private let model: EditorModel
    private let onSave: (ZoneLayout, Double) -> Void
    private let onClose: () -> Void
    private var window: NSWindow?
    private var observation: Any?

    init(display: Display, layout: ZoneLayout, gap: Double,
         onSave: @escaping (ZoneLayout, Double) -> Void, onClose: @escaping () -> Void) {
        self.display = display
        self.model = EditorModel(layout: layout, gap: gap)
        self.onSave = onSave
        self.onClose = onClose
    }

    func show() {
        let frame = Geometry.flip(display.visible, primaryHeight: Display.primaryHeight)
        let window = EditorWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.isReleasedWhenClosed = false

        let canvas = CanvasView(model: model)
        let toolbar = NSHostingView(rootView: Toolbar(
            model: model,
            save: { [weak self] in
                guard let self else { return }
                self.onSave(self.model.layout, self.model.gap)
                self.close()
            },
            cancel: { [weak self] in self?.close() }))
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(toolbar)
        NSLayoutConstraint.activate([
            toolbar.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            toolbar.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: -40),
        ])
        window.contentView = canvas

        // Redraw after any model change, once the new value is in place.
        observation = model.objectWillChange.sink { [weak canvas] in
            DispatchQueue.main.async { canvas?.needsDisplay = true }
        }

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
        window = nil
        observation = nil
        onClose()
    }
}
```

- [ ] **Step 2: Build, then commit**

Run: `swift build`
Expected: `Build complete!`

```bash
git add -A && git commit -m "feat: visual zone editor"
```

---

### Task 7: Menu bar app, packaging and README

**Interfaces:**
- Consumes: `LayoutStore`, `Config`, `Display`, `DragMonitor`, `EditorController`.

- [ ] **Step 1: App delegate and entry point**

**File `Sources/MacPowerZones/AppDelegate.swift`:**
```swift
import AppKit
import ServiceManagement
import MacPowerZonesCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = LayoutStore(url: LayoutStore.defaultURL)
    private lazy var config = store.load()
    private lazy var monitor = DragMonitor(config: { [unowned self] in self.config })
    private var statusItem: NSStatusItem?
    private var editor: EditorController?
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.split.3x1",
                                     accessibilityDescription: "Mac Power Zones")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        syncPermission()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.syncPermission()
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.monitor.cancelDrag()
            self?.editor?.close()
        }
    }

    /// Starts or stops snapping as the Accessibility permission changes.
    private func syncPermission() {
        if AXIsProcessTrusted() { monitor.start() } else { monitor.stop() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            menu.addItem(withTitle: "Snapping is off: Accessibility access needed", action: nil, keyEquivalent: "")
            add(menu, "Open Accessibility Settings…", #selector(openSettings))
            menu.addItem(.separator())
        }
        for display in Display.all() {
            let item = add(menu, "Edit Zones on \(display.name)…", #selector(editZones))
            item.representedObject = display.id
        }
        menu.addItem(.separator())
        let login = add(menu, "Launch at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func openSettings() {
        let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        NSWorkspace.shared.open(URL(string: url)!)
    }

    @objc private func editZones(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let display = Display.all().first(where: { $0.id == id }) else { return }
        editor?.close()
        editor = EditorController(
            display: display, layout: config.layout(for: id), gap: config.gap,
            onSave: { [weak self] layout, gap in self?.save(layout, gap: gap, for: id) },
            onClose: { [weak self] in self?.editor = nil })
        editor?.show()
    }

    private func save(_ layout: ZoneLayout, gap: Double, for id: String) {
        config.layouts[id] = layout
        config.gap = gap
        do { try store.save(config) } catch { NSAlert(error: error).runModal() }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
```

**File `Sources/MacPowerZones/main.swift`:**
```swift
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
```

- [ ] **Step 2: Bundle files**

**File `Info.plist`:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>MacPowerZones</string>
    <key>CFBundleIdentifier</key>
    <string>com.wiz.macpowerzones</string>
    <key>CFBundleName</key>
    <string>MacPowerZones</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
```

**File `Makefile`** (recipe lines start with a tab):
```makefile
.PHONY: test package install run clean

APP := MacPowerZones
SIGN_IDENTITY ?= ActiveMenuBar Local Development
INSTALL_APP := /Applications/$(APP).app

test:
	swift test

package:
	swift build -c release
	mkdir -p "$(APP).app/Contents/MacOS"
	cp Info.plist "$(APP).app/Contents/Info.plist"
	cp ".build/release/$(APP)" "$(APP).app/Contents/MacOS/$(APP)"
	codesign --force --sign "$(SIGN_IDENTITY)" "$(APP).app"

install: package
	pkill -x "$(APP)" || true
	rm -rf "$(INSTALL_APP)"
	cp -R "$(APP).app" "$(INSTALL_APP)"

run: install
	open "$(INSTALL_APP)"

clean:
	rm -rf .build "$(APP).app"
```

- [ ] **Step 3: README with the manual checklist**

**File `README.md`:**
````markdown
# Mac Power Zones

Hold Shift while dragging a window to snap it into a zone. Edit zones from the menu bar icon.

```bash
make run
```

On first launch, allow MacPowerZones in System Settings → Privacy & Security → Accessibility.

If macOS's own tiling gets in the way, turn off System Settings → Desktop & Dock → "Drag windows to screen edges to tile".

Layouts are saved in `~/Library/Application Support/MacPowerZones/layouts.json`.

## Manual checklist

- [ ] Grant Accessibility while the app is running: snapping starts without a restart.
- [ ] Shift pressed before a drag, and during a drag.
- [ ] Release Shift, and press Escape, during a drag: the window is not snapped.
- [ ] Shift-select text: no zones appear.
- [ ] Resize a window with Shift held: no zones appear.
- [ ] Snap System Settings into a small zone: it sits at the zone's top-left.
- [ ] Editor: template, split, merge, drag a line, change gap, Save; then change and Cancel.
- [ ] Quit and reopen: layouts are still there.
- [ ] Connect a second display, give it its own layout, disconnect, reconnect.
````

- [ ] **Step 4: Test, build, install, commit**

Run: `make test`
Expected: PASS, 16 tests.

Run: `make run`
Expected: a three-column icon appears in the menu bar and macOS asks for Accessibility access. The user grants it; do not grant it for them.

```bash
git add -A && git commit -m "feat: menu bar app and packaging"
```

- [ ] **Step 5: Work through the manual checklist in `README.md` with the user**

Record any failure, fix it with a test where the logic is in `MacPowerZonesCore`, and commit.
