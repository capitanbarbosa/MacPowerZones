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
            .appendingPathComponent("FancyZonesMac/layouts.json")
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
