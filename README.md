# FancyZones for Mac

Hold Shift while dragging a window to snap it into a zone. Edit zones from the menu bar icon.

```bash
make run
```

On first launch, allow FancyZonesMac in System Settings → Privacy & Security → Accessibility.

If macOS's own tiling gets in the way, turn off System Settings → Desktop & Dock → "Drag windows to screen edges to tile".

Layouts are saved in `~/Library/Application Support/FancyZonesMac/layouts.json`.

## Manual checklist

- [ ] Grant Accessibility while the app is running: snapping starts without a restart.
- [ ] Shift pressed before a drag, and during a drag.
- [ ] Release Shift, and press Escape, during a drag: the window is not snapped.
- [ ] Shift-select text: no zones appear.
- [ ] Resize a window with Shift held: no zones appear.
- [ ] Snap System Settings into a small zone: it sits at the zone's top-left.
- [ ] Editor: template, split, merge, drag a line, change gap, Save; then change and Cancel.
- [ ] Quit and reopen: layouts are still there.
- [ ] Connect a second display, give it its own layout, disconnect, reconnect.
