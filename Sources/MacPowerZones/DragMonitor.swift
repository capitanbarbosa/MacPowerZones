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

    /// Pre-snap sizes remembered per snapped window so dragging it away restores its original size.
    private var unsnapSizes: [AXUIElement: CGSize] = [:]
    private var unsnapRestoredThisDrag = false
    private var grabRatioX: CGFloat = 0.5
    private var grabOffsetY: CGFloat = 12

    /// Live linked-resize state for the current drag session.
    private var linkedNeighbors: [Int: (element: AXUIElement, startFrame: CGRect)] = [:]
    private var linkedSnapshots: [WindowSnapshot] = []
    private var linkedInitialized = false
    private var linkedGap: Double = 0
    private var lastLinkedUpdate: CFAbsoluteTime = 0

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
            let downPoint = mouse
            guard let found = WindowController.window(at: downPoint),
                  let frame = WindowController.frame(of: found) else { return }
            window = found
            drag = DragTracker(startFrame: frame)
            if frame.width > 0 {
                grabRatioX = min(max((downPoint.x - frame.minX) / frame.width, 0.05), 0.95)
            }
            grabOffsetY = max(0, downPoint.y - frame.minY)
        case .leftMouseDragged:
            guard let window, let startFrame = drag?.startFrame else { return }
            let currentFrame = WindowController.frame(of: window)
            if let currentFrame, drag?.isMoving == false && drag?.isResizing == false {
                drag?.observe(frame: currentFrame)
            }
            drag?.shiftHeld = event.modifierFlags.contains(.shift)

            // Restore pre-snap window size when dragging a snapped window away (without Shift)
            if drag?.isMoving == true,
               !event.modifierFlags.contains(.shift),
               !unsnapRestoredThisDrag,
               let savedSize = unsnapSizes[window],
               let currentFrame,
               hypot(currentFrame.minX - startFrame.minX, currentFrame.minY - startFrame.minY) > 12 {
                unsnapRestoredThisDrag = true
                unsnapSizes.removeValue(forKey: window)
                let pt = mouse
                let restoredOrigin = CGPoint(x: pt.x - savedSize.width * grabRatioX,
                                             y: pt.y - grabOffsetY)
                WindowController.fastSetFrame(CGRect(origin: restoredOrigin, size: savedSize), of: window)
                return
            }

            // Live linked resizing when dragging an edge of a window sharing a border with neighbors.
            // Holding Option temporarily disables linked resizing for this drag.
            if drag?.isResizing == true, let currentFrame {
                if event.modifierFlags.contains(.option) {
                    linkedInitialized = false
                    linkedNeighbors.removeAll()
                    linkedSnapshots.removeAll()
                } else {
                    updateLinkedResize(activeWindow: window, startFrame: startFrame, currentFrame: currentFrame, throttle: true)
                }
            }
            refresh()
        case .flagsChanged:
            drag?.shiftHeld = event.modifierFlags.contains(.shift)
            refresh()
        case .keyDown:
            if event.keyCode == 53 { cancelDrag() }  // Escape
        case .leftMouseUp:
            if let window, let target, let startFrame = drag?.startFrame {
                if unsnapSizes[window] == nil {
                    unsnapSizes[window] = startFrame.size
                }
                // Let the window server finish its own move first.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    WindowController.setFrame(target, of: window)
                }
            } else if let window, drag?.isResizing == true, linkedInitialized,
                      let startFrame = drag?.startFrame,
                      let finalFrame = WindowController.frame(of: window),
                      !NSEvent.modifierFlags.contains(.option) {
                // Final sync pass after mouse release to avoid any 1–2 px drift.
                updateLinkedResize(activeWindow: window, startFrame: startFrame, currentFrame: finalFrame, throttle: false)
                unsnapSizes.removeValue(forKey: window)
            }
            reset()
        default:
            break
        }
    }

    private func updateLinkedResize(activeWindow: AXUIElement, startFrame: CGRect, currentFrame: CGRect, throttle: Bool) {
        let now = CFAbsoluteTimeGetCurrent()
        if throttle, now - lastLinkedUpdate < 0.016 { return }
        lastLinkedUpdate = now

        if !linkedInitialized {
            let moved = LinkedResize.movedEdges(from: startFrame, to: currentFrame)
            guard !moved.isEmpty else { return }
            linkedGap = config().gap
            let others = WindowController.onScreenWindows(excluding: activeWindow)
            let snaps = others.enumerated().map { WindowSnapshot(id: $0.offset, frame: $0.element.frame) }
            let matched = LinkedResize.linkedNeighbors(for: startFrame, edge: moved, among: snaps, gap: linkedGap)
            linkedSnapshots = matched
            linkedNeighbors = Dictionary(uniqueKeysWithValues: matched.map { snap in
                (snap.id, (others[snap.id].element, snap.frame))
            })
            linkedInitialized = true
        }

        guard !linkedSnapshots.isEmpty else { return }
        let updates = LinkedResize.computeFrames(
            activeStart: startFrame,
            activeCurrent: currentFrame,
            neighbors: linkedSnapshots,
            gap: linkedGap
        )
        for (id, frame) in updates {
            if let entry = linkedNeighbors[id] {
                WindowController.fastSetFrame(frame, of: entry.element)
            }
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
        unsnapRestoredThisDrag = false
        linkedNeighbors.removeAll()
        linkedSnapshots.removeAll()
        linkedInitialized = false
        overlay.hide()
    }
}
