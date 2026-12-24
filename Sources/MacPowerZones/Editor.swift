import AppKit
import SwiftUI
import MacPowerZonesCore

final class EditorModel: ObservableObject {
    @Published var layout: ZoneLayout
    @Published var gap: Double
    @Published var selection: Int?
    let displayVisibleSize: CGSize

    /// Templates the user saved. Every change is reported through `onTemplatesChange`.
    @Published var templates: [LayoutTemplate]
    private let onTemplatesChange: ([LayoutTemplate]) -> Void

    /// The template these zones belong to. Edits stay in it, and Save overwrites it.
    @Published var activeTemplate: String?

    init(layout: ZoneLayout, gap: Double, displayVisibleSize: CGSize, templates: [LayoutTemplate], activeTemplate: String?,
         onTemplatesChange: @escaping ([LayoutTemplate]) -> Void) {
        self.layout = layout
        self.gap = gap
        self.displayVisibleSize = displayVisibleSize
        self.templates = templates
        self.onTemplatesChange = onTemplatesChange
        if let activeTemplate, LayoutTemplate.layout(named: activeTemplate, among: templates) != nil {
            self.activeTemplate = activeTemplate
        } else {
            self.activeTemplate = LayoutTemplate.name(matching: layout, among: templates)
        }
    }

    /// What the template menu shows: the template being edited, or "Custom" when there is none.
    var currentTemplateName: String { activeTemplate ?? "Custom" }

    /// Index of the saved template being edited, if any (the one Rename applies to).
    var currentCustomIndex: Int? {
        guard let activeTemplate else { return nil }
        return templates.firstIndex { $0.name == activeTemplate }
    }

    /// Called on Save: writes the zones back into the template being edited.
    func overwriteActiveTemplate() {
        guard let activeTemplate,
              LayoutTemplate.layout(named: activeTemplate, among: templates) != layout else { return }
        templates = LayoutTemplate.saving(layout, as: activeTemplate, among: templates)
        onTemplatesChange(templates)
    }

    func newTemplate() {
        guard let name = askForName(title: "Add new template",
                                    message: "Saves the current zones so you can use them again.",
                                    initial: LayoutTemplate.suggestedName(among: templates),
                                    button: "Save", excluding: nil) else { return }
        templates.append(LayoutTemplate(name: name, layout: layout))
        activeTemplate = name
        onTemplatesChange(templates)
    }

    func renameTemplate(at index: Int) {
        guard templates.indices.contains(index),
              let name = askForName(title: "Rename template", message: "Choose a new name.",
                                    initial: templates[index].name, button: "Rename",
                                    excluding: index) else { return }
        if activeTemplate == templates[index].name { activeTemplate = name }
        templates[index].name = name
        onTemplatesChange(templates)
    }

    /// Asks until the name is usable. Returns nil if the user cancels.
    private func askForName(title: String, message: String, initial: String,
                            button: String, excluding index: Int?) -> String? {
        var text = initial
        var info = message
        while true {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = info
            alert.addButton(withTitle: button)
            alert.addButton(withTitle: "Cancel")
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
            field.stringValue = text
            alert.accessoryView = field
            alert.window.initialFirstResponder = field
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }
            let name = LayoutTemplate.cleaned(field.stringValue)
            if LayoutTemplate.isNameAvailable(name, among: templates, excluding: index) { return name }
            info = name.isEmpty ? "Enter a name." : "“\(name)” is already used. Pick another name."
            text = name
        }
    }

    func apply(_ template: LayoutTemplate) {
        layout = template.layout
        activeTemplate = template.name
        selection = nil
    }

    func applyUltrawide16x9(mainOnLeft: Bool) {
        let aspect = displayVisibleSize.height > 0 ? Double(displayVisibleSize.width / displayVisibleSize.height) : 16.0 / 9.0
        layout = LayoutTemplate.ultrawide16x9(aspectRatio: aspect, mainOnLeft: mainOnLeft)
        activeTemplate = nil
        selection = nil
    }

    func addZone() { selection = layout.addZone() }

    func deleteSelected() {
        guard let index = selection, layout.removeZone(index) else { return NSSound.beep() }
        selection = nil
    }

    enum Arrangement { case front, forward, backward, back }

    /// Changes the selected zone's place in the stacking order; later zones sit on top.
    func arrange(_ arrangement: Arrangement) {
        guard let index = selection, layout.zones.indices.contains(index) else { return }
        let target: Int
        switch arrangement {
        case .front: target = layout.zones.count - 1
        case .forward: target = index + 1
        case .backward: target = index - 1
        case .back: target = 0
        }
        selection = layout.reorder(index, to: target)
    }
}

private final class CanvasView: NSView {
    private struct Drag {
        let index: Int
        let start: CGPoint
        let original: FracRect
        let originalLayout: ZoneLayout
        let edges: Edges
    }

    private let model: EditorModel
    private var drag: Drag?
    /// How close to an edge (in points) a click grabs it for resizing.
    private let reach: CGFloat = 10
    /// How close (in points) an edge must be to another edge to stick to it.
    private let snapDistance = 8.0

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    private func rect(_ zone: FracRect) -> CGRect {
        CGRect(x: zone.x * bounds.width, y: zone.y * bounds.height,
               width: zone.w * bounds.width, height: zone.h * bounds.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.55).setFill()
        bounds.fill()
        let zones = model.layout.zones
        for index in zones.indices { drawZone(index, selected: index == model.selection) }
        if let selected = model.selection, zones.indices.contains(selected) {
            drawHandles(around: rect(zones[selected]))
        }
    }

    private func drawZone(_ index: Int, selected: Bool) {
        let zone = model.layout.zones[index]
        let frame = Geometry.frame(of: zone, in: bounds, gap: model.gap)
        let path = NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10)
        NSColor.controlAccentColor.withAlphaComponent(selected ? 0.6 : 0.3).setFill()
        path.fill()
        NSColor.white.setStroke()
        path.lineWidth = selected ? 3 : 1
        path.stroke()
        let label = "\(index + 1)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 22), .foregroundColor: NSColor.white,
        ]
        let size = label.size(withAttributes: attributes)
        label.draw(at: CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2 - 12),
                   withAttributes: attributes)

        let pxW = Int((zone.w * Double(model.displayVisibleSize.width)).rounded())
        let pxH = Int((zone.h * Double(model.displayVisibleSize.height)).rounded())
        let pctW = Int((zone.w * 100).rounded())
        let pctH = Int((zone.h * 100).rounded())
        let info = "\(pxW) × \(pxH) · \(pctW)% × \(pctH)%" as NSString
        let infoAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: selected ? .semibold : .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(selected ? 0.95 : 0.78),
        ]
        let infoSize = info.size(withAttributes: infoAttrs)
        if frame.width > infoSize.width + 20, frame.height > 70 {
            let pillRect = CGRect(x: frame.midX - infoSize.width / 2 - 8,
                                  y: frame.midY + size.height / 2 - 4,
                                  width: infoSize.width + 16,
                                  height: infoSize.height + 6)
            NSColor.black.withAlphaComponent(selected ? 0.5 : 0.3).setFill()
            NSBezierPath(roundedRect: pillRect, xRadius: 6, yRadius: 6).fill()
            info.draw(at: CGPoint(x: pillRect.minX + 8, y: pillRect.minY + 3), withAttributes: infoAttrs)
        }
    }

    private func drawHandles(around box: CGRect) {
        let outline = NSBezierPath(rect: box)
        outline.setLineDash([6, 4], count: 2, phase: 0)
        NSColor.white.setStroke()
        outline.stroke()
        for x in [box.minX, box.midX, box.maxX] {
            for y in [box.minY, box.midY, box.maxY] where !(x == box.midX && y == box.midY) {
                let handle = NSBezierPath(ovalIn: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
                NSColor.white.setFill()
                handle.fill()
                NSColor.controlAccentColor.setStroke()
                handle.stroke()
            }
        }
    }

    /// The edges of `zone` that a click at `point` grabs, if any.
    private func edges(at point: CGPoint, of zone: FracRect) -> Edges? {
        let box = rect(zone)
        guard box.insetBy(dx: -reach, dy: -reach).contains(point) else { return nil }
        var edges: Edges = []
        if abs(point.x - box.minX) <= reach { edges.insert(.left) }
        else if abs(point.x - box.maxX) <= reach { edges.insert(.right) }
        if abs(point.y - box.minY) <= reach { edges.insert(.top) }
        else if abs(point.y - box.maxY) <= reach { edges.insert(.bottom) }
        return edges.isEmpty ? nil : edges
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        // The toolbar sits above the zones: clicks on it never reach the zones underneath.
        if subviews.contains(where: { $0.frame.contains(point) }) { return }
        let zones = model.layout.zones
        if let selected = model.selection, zones.indices.contains(selected),
           let edges = edges(at: point, of: zones[selected]) {
            drag = Drag(index: selected, start: point, original: zones[selected],
                        originalLayout: model.layout, edges: edges)
        } else if let index = zoneToSelect(at: point, cycling: event.modifierFlags.contains(.command)) {
            model.selection = index
            drag = Drag(index: index, start: point, original: zones[index],
                        originalLayout: model.layout, edges: .all)
        } else {
            model.selection = nil
        }
    }

    /// The topmost zone under the point; with `cycling`, the next one down from the selected zone.
    private func zoneToSelect(at point: CGPoint, cycling: Bool) -> Int? {
        let hits = model.layout.zoneIndices(atX: point.x / bounds.width, y: point.y / bounds.height)
        guard cycling, let selected = model.selection, let position = hits.firstIndex(of: selected) else {
            return hits.first
        }
        return hits[(position + 1) % hits.count]
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag, model.layout.zones.indices.contains(drag.index) else { return }
        let point = convert(event.locationInWindow, from: nil)
        let freeResize = event.modifierFlags.contains(.option)
        let dx = Double(point.x - drag.start.x) / bounds.width
        let dy = Double(point.y - drag.start.y) / bounds.height
        let snapX = freeResize ? 0 : snapDistance / bounds.width
        let snapY = freeResize ? 0 : snapDistance / bounds.height
        if drag.edges != .all, !freeResize {
            model.layout = drag.originalLayout.resizingShared(
                index: drag.index, edges: drag.edges, dx: dx, dy: dy, snapX: snapX, snapY: snapY)
        } else {
            let others = model.layout.zones.enumerated().filter { $0.offset != drag.index }.map(\.element)
            model.layout.zones[drag.index] = drag.original.dragged(
                drag.edges, dx: dx, dy: dy, others: others, snapX: snapX, snapY: snapY)
        }
    }

    override func mouseUp(with event: NSEvent) { drag = nil }
}

private struct Toolbar: View {
    @ObservedObject var model: EditorModel
    let save: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text("Drag a zone to move it, drag shared edges to resize neighbors together. ⌘-click picks underneath. Hold ⌥ for free single-zone resize.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("New template") { model.newTemplate() }
                Menu(model.currentTemplateName) {
                    ForEach(LayoutTemplate.builtInList(overriddenBy: model.templates), id: \.name) { template in
                        Button(template.name) { model.apply(template) }
                    }
                    Divider()
                    Button("16:9 + Side") { model.applyUltrawide16x9(mainOnLeft: true) }
                    Button("Side + 16:9") { model.applyUltrawide16x9(mainOnLeft: false) }
                    if !model.templates.isEmpty {
                        Divider()
                        ForEach(model.templates.indices, id: \.self) { index in
                            Button(model.templates[index].name) { model.apply(model.templates[index]) }
                        }
                    }
                    if let index = model.currentCustomIndex {
                        Divider()
                        Button("Rename “\(model.templates[index].name)”…") { model.renameTemplate(at: index) }
                    }
                }
                .frame(minWidth: 120)
                Button("New zone") { model.addZone() }
                Divider().frame(height: 18)
                Menu("Order") {
                    Button("Bring to Front") { model.arrange(.front) }
                    Button("Bring Forward") { model.arrange(.forward) }
                    Button("Send Backward") { model.arrange(.backward) }
                    Button("Send to Back") { model.arrange(.back) }
                }
                .frame(width: 80)
                .disabled(model.selection == nil)
                Button("Delete") { model.deleteSelected() }
                    .disabled(model.selection == nil || model.layout.zones.count < 2)
                Text("Gap")
                Slider(value: $model.gap, in: 0...32, step: 2).frame(width: 120)
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }
        }
        .padding(12)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.2)))
        .fixedSize()
    }
}

private final class EditorWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

final class EditorController {
    private let display: Display
    private let model: EditorModel
    private let onSave: (ZoneLayout, Double, String?) -> Void
    private let onClose: () -> Void
    private var window: NSWindow?
    private var observation: Any?

    init(display: Display, layout: ZoneLayout, gap: Double, templates: [LayoutTemplate],
         activeTemplate: String?, onTemplatesChange: @escaping ([LayoutTemplate]) -> Void,
         onSave: @escaping (ZoneLayout, Double, String?) -> Void, onClose: @escaping () -> Void) {
        self.display = display
        self.model = EditorModel(layout: layout, gap: gap, displayVisibleSize: display.visible.size,
                                 templates: templates, activeTemplate: activeTemplate,
                                 onTemplatesChange: onTemplatesChange)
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
                self.model.overwriteActiveTemplate()
                self.onSave(self.model.layout, self.model.gap, self.model.activeTemplate)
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
