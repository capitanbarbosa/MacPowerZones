import AppKit
import ServiceManagement
import MacPowerZonesCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = LayoutStore(url: LayoutStore.defaultURL)
    private lazy var config = store.load()
    private lazy var monitor = DragMonitor(config: { [unowned self] in self.config })
    private var statusItem: NSStatusItem?
    private var editor: EditorController?
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.split.3x1",
                                     accessibilityDescription: "Mac Power Zones")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        syncPermission()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.syncPermission()
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.monitor.cancelDrag()
            self?.monitor.restart()
            self?.editor?.close()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.monitor.restart()
        }
    }

    /// Starts or stops snapping as the Accessibility permission changes.
    private func syncPermission() {
        if AXIsProcessTrusted() { monitor.start() } else { monitor.stop() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            menu.addItem(withTitle: "Snapping is off: Accessibility access needed", action: nil, keyEquivalent: "")
            add(menu, "Open Accessibility Settings…", #selector(openSettings))
            menu.addItem(.separator())
        }
        for display in Display.all() {
            let item = add(menu, "Edit Zones on \(display.name)…", #selector(editZones))
            item.representedObject = display.id
        }
        menu.addItem(.separator())
        let login = add(menu, "Launch at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func openSettings() {
        let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        NSWorkspace.shared.open(URL(string: url)!)
    }

    @objc private func editZones(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let display = Display.all().first(where: { $0.id == id }) else { return }
        editor?.close()
        editor = EditorController(
            display: display, layout: config.layout(for: id), gap: config.gap,
            templates: config.templates, activeTemplate: config.activeTemplates[id],
            onTemplatesChange: { [weak self] in self?.saveTemplates($0) },
            onSave: { [weak self] layout, gap, template in self?.save(layout, gap: gap, template: template, for: id) },
            onClose: { [weak self] in self?.editor = nil })
        editor?.show()
    }

    /// Templates are saved as soon as they change, whether or not the layout is saved.
    private func saveTemplates(_ templates: [LayoutTemplate]) {
        config.templates = templates
        do { try store.save(config) } catch { NSAlert(error: error).runModal() }
    }

    private func save(_ layout: ZoneLayout, gap: Double, template: String?, for id: String) {
        config.layouts[id] = layout
        config.activeTemplates[id] = template
        config.gap = gap
        do { try store.save(config) } catch { NSAlert(error: error).runModal() }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
