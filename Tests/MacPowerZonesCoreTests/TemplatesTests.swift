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

    func testUltrawide16x9On3440x1440() {
        let layout = LayoutTemplate.ultrawide16x9(aspectRatio: 3440.0 / 1440.0, mainOnLeft: true)
        XCTAssertEqual(layout.zones.count, 2)
        XCTAssertEqual(layout.zones[0].w * 3440.0, 2560.0, accuracy: 1.0)
        XCTAssertEqual(layout.zones[1].w * 3440.0, 880.0, accuracy: 1.0)
        let right = LayoutTemplate.ultrawide16x9(aspectRatio: 3440.0 / 1440.0, mainOnLeft: false)
        XCTAssertEqual(right.zones[0].w * 3440.0, 880.0, accuracy: 1.0)
        XCTAssertEqual(right.zones[1].w * 3440.0, 2560.0, accuracy: 1.0)
    }

    func testUltrawide16x9FallsBackOnStandardDisplay() {
        let layout = LayoutTemplate.ultrawide16x9(aspectRatio: 16.0 / 9.0)
        XCTAssertEqual(layout, .columns(2))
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

final class OverwriteTemplateTests: XCTestCase {
    func testOverwritingSavedTemplateReplacesItsZones() {
        let saved = [LayoutTemplate(name: "Coding", layout: .priority)]
        let result = LayoutTemplate.saving(.columns(2), as: "Coding", among: saved)
        XCTAssertEqual(result, [LayoutTemplate(name: "Coding", layout: .columns(2))])
    }

    func testOverwritingBuiltInSavesAnOverrideWithTheSameName() {
        let result = LayoutTemplate.saving(.columns(5), as: "2 columns", among: [])
        XCTAssertEqual(result, [LayoutTemplate(name: "2 columns", layout: .columns(5))])
        XCTAssertEqual(LayoutTemplate.name(matching: .columns(5), among: result), "2 columns")
    }

    func testMenuListHidesBuiltInsThatHaveBeenOverridden() {
        let custom = [LayoutTemplate(name: "2 columns", layout: .columns(5))]
        let names = LayoutTemplate.builtInList(overriddenBy: custom).map(\.name)
        XCTAssertFalse(names.contains("2 columns"))
        XCTAssertTrue(names.contains("3 columns"))
    }

    func testLayoutOfNamedTemplatePrefersSavedOne() {
        let custom = [LayoutTemplate(name: "2 columns", layout: .columns(5))]
        XCTAssertEqual(LayoutTemplate.layout(named: "2 columns", among: custom), .columns(5))
        XCTAssertEqual(LayoutTemplate.layout(named: "3 columns", among: custom), .columns(3))
        XCTAssertNil(LayoutTemplate.layout(named: "Nope", among: custom))
    }
}

final class ActiveTemplateConfigTests: XCTestCase {
    func testOldFileWithoutActiveTemplatesStillLoads() throws {
        let json = #"{"version":1,"gap":0,"layouts":{}}"#
        let config = try JSONDecoder().decode(Config.self, from: Data(json.utf8))
        XCTAssertEqual(config.activeTemplates, [:])
    }

    func testActiveTemplatesRoundTrip() throws {
        var config = Config()
        config.activeTemplates["A"] = "Coding"
        let back = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config))
        XCTAssertEqual(back.activeTemplates["A"], "Coding")
    }
}
