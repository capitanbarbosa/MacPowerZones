import AppKit
import MacPowerZonesCore

LayoutStore.migrate(from: LayoutStore.legacyFolderURL, to: LayoutStore.defaultURL.deletingLastPathComponent())

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
