# Mac Power Zones

Hold Shift while dragging a window to snap it into a zone. Edit zones from the menu bar icon: zones can overlap, and you drag them to move and drag their edges to resize. Zones are stacked: the numbers show the order and a higher number is on top. Where zones overlap, dropping a window picks the topmost one under the pointer. Use the Order menu in the editor to change the stacking, and ⌘-click to select the zone underneath.

```bash
make run
```

Or download the latest signed and notarized `.dmg` from the [Releases](https://github.com/capitanbarbosa/MacPowerZones/releases) page, open it, and drag Mac Power Zones to Applications. It runs on macOS 14 or later, on Apple silicon and Intel.

On first launch, allow MacPowerZones in System Settings → Privacy & Security → Accessibility.

If macOS's own tiling gets in the way, turn off System Settings → Desktop & Dock → "Drag windows to screen edges to tile".

Layouts are saved in `~/Library/Application Support/MacPowerZones/layouts.json`.

## Manual checklist

- [ ] Grant Accessibility while the app is running: snapping starts without a restart.
- [ ] Shift pressed before a drag, and during a drag.
- [ ] Release Shift, and press Escape, during a drag: the window is not snapped.
- [ ] Shift-select text: no zones appear.
- [ ] Resize a window with Shift held: no zones appear.
- [ ] Snap System Settings into a small zone: it sits at the zone's top-left.
- [ ] Templates: the menu shows the name of the template you picked and says Custom after an edit; New template saves one; Rename works; names that are empty or already used are refused; saved templates are still there after quitting.
- [ ] Editor: template, new zone, drag a zone, resize by an edge and a corner, overlap two zones, change the order, delete, change gap, Save; then change and Cancel.
- [ ] Overlapping zones: dropping a window on the overlap picks the topmost zone; after changing the order with the Order menu, it picks the new topmost.
- [ ] ⌘-click on an overlap selects the zone underneath, and repeating cycles through them.
- [ ] Quit and reopen: layouts are still there.
- [ ] Connect a second display, give it its own layout, disconnect, reconnect.

## Releasing

```bash
NOTARY_PROFILE=<notarytool profile> make release
```

Builds a universal app, signs it with your Developer ID Application certificate, notarizes the DMG and writes it to `dist/`.
