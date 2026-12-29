import Foundation

/// A named set of zones the editor can apply.
public struct LayoutTemplate: Codable, Equatable {
    public var name: String
    public var layout: ZoneLayout

    public init(name: String, layout: ZoneLayout) {
        self.name = name
        self.layout = layout
    }

    public static let builtIn: [LayoutTemplate] = [
        LayoutTemplate(name: "2 columns", layout: .columns(2)),
        LayoutTemplate(name: "3 columns", layout: .columns(3)),
        LayoutTemplate(name: "2 rows", layout: .rows(2)),
        LayoutTemplate(name: "2 × 2 grid", layout: .grid(columns: 2, rows: 2)),
        LayoutTemplate(name: "Large centre", layout: .priority),
        LayoutTemplate(name: "One zone", layout: .columns(1)),
    ]

    /// Adaptive 16:9 + Side layout computed for a display's aspect ratio (width / height).
    /// Falls back to 2 equal columns when the display is not significantly wider than 16:9.
    public static func ultrawide16x9(aspectRatio: Double, mainOnLeft: Bool = true) -> ZoneLayout {
        let targetAspect = 16.0 / 9.0
        guard aspectRatio > targetAspect + 0.05 else { return .columns(2) }
        let rawMain = targetAspect / aspectRatio
        let mainWidth = min(max(rawMain, ZoneLayout.minSize), 1.0 - ZoneLayout.minSize)
        let sideWidth = 1.0 - mainWidth
        if mainOnLeft {
            return ZoneLayout(zones: [
                FracRect(x: 0, y: 0, w: mainWidth, h: 1),
                FracRect(x: mainWidth, y: 0, w: sideWidth, h: 1),
            ])
        } else {
            return ZoneLayout(zones: [
                FracRect(x: 0, y: 0, w: sideWidth, h: 1),
                FracRect(x: sideWidth, y: 0, w: mainWidth, h: 1),
            ])
        }
    }

    /// `custom` with the template called `name` set to `layout`. A saved template of that
    /// name is replaced; for a built-in name a saved copy is added, which then takes its place.
    public static func saving(_ layout: ZoneLayout, as name: String,
                              among custom: [LayoutTemplate]) -> [LayoutTemplate] {
        var result = custom
        if let index = result.firstIndex(where: { $0.name == name }) {
            result[index].layout = layout
        } else {
            result.append(LayoutTemplate(name: name, layout: layout))
        }
        return result
    }

    /// Built-in templates, minus any that a saved template of the same name replaces.
    public static func builtInList(overriddenBy custom: [LayoutTemplate]) -> [LayoutTemplate] {
        builtIn.filter { built in !custom.contains { $0.name == built.name } }
    }

    /// The zones of the template called `name`; saved templates win over built-in ones.
    public static func layout(named name: String, among custom: [LayoutTemplate]) -> ZoneLayout? {
        (custom + builtIn).first { $0.name == name }?.layout
    }

    public static func cleaned(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The name of the template whose zones are exactly `layout`. Saved templates come
    /// before built-in ones. Nil when the layout has been edited or never saved.
    public static func name(matching layout: ZoneLayout, among custom: [LayoutTemplate]) -> String? {
        (custom + builtIn).first { $0.layout == layout }?.name
    }

    /// A name is usable when it is not empty and not already taken (ignoring case and
    /// surrounding spaces) by a built-in template or a saved one other than `index`.
    public static func isNameAvailable(_ name: String, among custom: [LayoutTemplate],
                                       excluding index: Int? = nil) -> Bool {
        let wanted = cleaned(name).lowercased()
        guard !wanted.isEmpty else { return false }
        let others = custom.enumerated().filter { $0.offset != index }.map(\.element.name)
        return !(builtIn.map(\.name) + others).contains { cleaned($0).lowercased() == wanted }
    }

    public static func suggestedName(among custom: [LayoutTemplate]) -> String {
        var number = 1
        while !isNameAvailable("Template \(number)", among: custom) { number += 1 }
        return "Template \(number)"
    }
}
