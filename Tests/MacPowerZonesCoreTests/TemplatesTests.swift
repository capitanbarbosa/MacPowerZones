import XCTest
@testable import MacPowerZonesCore

final class TemplatesTests: XCTestCase {
    let mine = LayoutTemplate(name: "Coding", layout: ZoneLayout(zones: [FracRect(x: 0, y: 0, w: 0.7, h: 1)]))

    func testBuiltInNamesAreUnique() {
        let names = LayoutTemplate.builtIn.map { $0.name.lowercased() }
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertTrue(names.contains("3 columns"))
    }

    func testNameOfTheMatchingTemplate() {
        XCTAssertEqual(LayoutTemplate.name(matching: .columns(3), among: []), "3 columns")
        XCTAssertEqual(LayoutTemplate.name(matching: mine.layout, among: [mine]), "Coding")
        XCTAssertNil(LayoutTemplate.name(matching: mine.layout, among: []), "an unsaved layout has no name")
    }

    func testSavedTemplateWinsOverABuiltInWithTheSameZones() {
        let copy = LayoutTemplate(name: "Mine", layout: .columns(3))
        XCTAssertEqual(LayoutTemplate.name(matching: .columns(3), among: [copy]), "Mine")
    }

    func testNameRules() {
        XCTAssertFalse(LayoutTemplate.isNameAvailable("", among: []))
        XCTAssertFalse(LayoutTemplate.isNameAvailable("   ", among: []))
        XCTAssertFalse(LayoutTemplate.isNameAvailable("2 COLUMNS", among: []), "built-in name")
        XCTAssertFalse(LayoutTemplate.isNameAvailable(" coding ", among: [mine]), "saved name, ignoring case and spaces")
        XCTAssertTrue(LayoutTemplate.isNameAvailable("Writing", among: [mine]))
        XCTAssertTrue(LayoutTemplate.isNameAvailable("Coding", among: [mine], excluding: 0), "a template may keep its own name")
    }

    func testSuggestedNameSkipsTakenOnes() {
        let taken = [LayoutTemplate(name: "Template 1", layout: .columns(1))]
        XCTAssertEqual(LayoutTemplate.suggestedName(among: []), "Template 1")
        XCTAssertEqual(LayoutTemplate.suggestedName(among: taken), "Template 2")
    }
}

final class ConfigTemplatesTests: XCTestCase {
    var directory: URL!
    var url: URL { directory.appendingPathComponent("layouts.json") }

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    func testTemplatesRoundTrip() throws {
        var config = Config()
        config.templates = [LayoutTemplate(name: "Coding", layout: .priority)]
        let store = LayoutStore(url: url)
        try store.save(config)
        XCTAssertEqual(store.load().templates, config.templates)
    }

    func testFileSavedBeforeTemplatesExistedStillLoads() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let old = #"{"version":1,"gap":4,"layouts":{"A":{"zones":[{"x":0,"y":0,"w":1,"h":1}]}}}"#
        try Data(old.utf8).write(to: url)
        let config = LayoutStore(url: url).load()
        XCTAssertEqual(config.gap, 4)
        XCTAssertEqual(config.layouts["A"]?.zones.count, 1)
        XCTAssertEqual(config.templates, [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.appendingPathExtension("bak").path),
                       "an older file is not a damaged file")
    }
}
