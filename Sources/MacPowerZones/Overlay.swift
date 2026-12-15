import AppKit
import MacPowerZonesCore

private final class ZonesView: NSView {
    var frames: [CGRect] = []
    var highlight: Int?
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        // Zones are drawn bottom to top; the highlighted one goes last so it stays visible.
        let order = frames.indices.filter { $0 != highlight } + frames.indices.filter { $0 == highlight }
        for index in order {
            let frame = frames[index]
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
    /// Created for each drag and closed afterwards. A panel kept across sleep or a display
    /// change can end up bound to a display that is gone, and then draws nothing.
    private var panel: NSPanel?

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = view
        return panel
    }

    func show(display: Display, layout: ZoneLayout, gap: Double, highlight: Int?) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.setFrame(Geometry.flip(display.visible, primaryHeight: Display.primaryHeight), display: false)
        view.frames = layout.zones.map {
            Geometry.frame(of: $0, in: display.visible, gap: gap)
                .offsetBy(dx: -display.visible.minX, dy: -display.visible.minY)
        }
        view.highlight = highlight
        view.needsDisplay = true
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.close()
        panel = nil
    }
}
