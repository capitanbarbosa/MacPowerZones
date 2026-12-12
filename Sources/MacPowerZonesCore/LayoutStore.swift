import Foundation

public struct Config: Codable, Equatable {
    public static let currentVersion = 1
    public var version = Config.currentVersion
    public var gap = 0.0
    public var layouts: [String: ZoneLayout] = [:]
    /// Templates the user saved; available on every display.
    public var templates: [LayoutTemplate] = []
    /// The template each display's zones came from, by display id. Save overwrites it.
    public var activeTemplates: [String: String] = [:]
    public init() {}

    private enum CodingKeys: String, CodingKey { case version, gap, layouts, templates, activeTemplates }

    /// Files saved before templates existed have no `templates` key and must still load.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        gap = try values.decode(Double.self, forKey: .gap)
        layouts = try values.decode([String: ZoneLayout].self, forKey: .layouts)
        templates = try values.decodeIfPresent([LayoutTemplate].self, forKey: .templates) ?? []
        activeTemplates = try values.decodeIfPresent([String: String].self, forKey: .activeTemplates) ?? [:]
    }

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

    /// Where layouts were kept under the app's former name, FancyZonesMac.
    public static var legacyFolderURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FancyZonesMac")
    }

    /// Moves a folder saved under the old app name to the new one. Does nothing if the old
    /// folder is missing or the new one already exists.
    public static func migrate(from old: URL, to new: URL) {
        let files = FileManager.default
        guard files.fileExists(atPath: old.path), !files.fileExists(atPath: new.path) else { return }
        try? files.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.moveItem(at: old, to: new)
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
