import AppKit
import MacPowerZonesCore

final class DragMonitor {
    private let config: () -> Config
    private let overlay = Overlay()
    private var monitor: Any?
    private var window: AXUIElement?
    private var drag: DragTracker?
    /// Frame the window gets if the mouse is released now.
    private var target: CGRect?

    init(config: @escaping () -> Config) { self.config = config }

    func start() {
        guard monitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .flagsChanged, .keyDown]
        monitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        reset()
    }

    /// Starts the event monitor again and drops any leftover state. Used after sleep and
    /// display changes, when macOS may have stopped delivering events to the old monitor.
    func restart() {
        guard monitor != nil else { return }
        stop()
        start()
    }

    func cancelDrag() {
        drag?.cancel()
        refresh()
    }

    private var mouse: CGPoint {
        Geometry.flip(NSEvent.mouseLocation, primaryHeight: Display.primaryHeight)
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            reset()
            guard let found = WindowController.window(at: mouse),
                  let frame = WindowController.frame(of: found) else { return }
            window = found
            drag = DragTracker(startFrame: frame)
        case .leftMouseDragged:
            guard let window, drag != nil else { return }
            if drag?.isMoving == false, let frame = WindowController.frame(of: window) {
                drag?.observe(frame: frame)
            }
            drag?.shiftHeld = event.modifierFlags.contains(.shift)
            refresh()
        case .flagsChanged:
            drag?.shiftHeld = event.modifierFlags.contains(.shift)
            refresh()
        case .keyDown:
            if event.keyCode == 53 { cancelDrag() }  // Escape
        case .leftMouseUp:
            if let window, let target {
                // Let the window server finish its own move first.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    WindowController.setFrame(target, of: window)
                }
            }
            reset()
        default:
            break
        }
    }

    private func refresh() {
        target = nil
        let point = mouse
        guard drag?.showsZones == true,
              let display = Display.all().first(where: { $0.frame.contains(point) }) else {
            overlay.hide()
            return
        }
        let current = config()
        let layout = current.layout(for: display.id)
        let index = layout.zoneIndex(
            atX: (point.x - display.visible.minX) / display.visible.width,
            y: (point.y - display.visible.minY) / display.visible.height)
        if let index {
            target = Geometry.frame(of: layout.zones[index], in: display.visible, gap: current.gap)
        }
        overlay.show(display: display, layout: layout, gap: current.gap, highlight: index)
    }

    private func reset() {
        window = nil
        drag = nil
        target = nil
        overlay.hide()
    }
}
