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
