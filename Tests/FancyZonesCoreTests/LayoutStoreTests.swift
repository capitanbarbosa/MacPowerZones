import XCTest
@testable import FancyZonesCore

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
