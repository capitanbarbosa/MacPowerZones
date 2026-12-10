import AppKit
import SwiftUI
import FancyZonesCore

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
