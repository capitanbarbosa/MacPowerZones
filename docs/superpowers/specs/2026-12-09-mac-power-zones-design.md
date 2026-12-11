# Mac Power Zones: version 1 design

Date: 2026-12-09. Status: design approved in chat, spec awaiting review.

## Goal

A personal macOS menu bar app that copies the core of Windows PowerToys FancyZones: define zones on each monitor, then Shift-drag a window into one. It only has to run on the author's Mac (macOS 26, Apple silicon).

## Scope

In version 1:

- Shift-drag snapping.
- A visual zone editor.
- A separate saved layout for each display.

Not in version 1: keyboard snapping, spanning several zones, per-Space layouts, licensing, auto-update, notarization, Mac App Store.

## Approach

Native Swift, built with Swift Package Manager and a Makefile that assembles the `.app` bundle. AppKit for the menu bar item and overlay windows, SwiftUI for the editor's controls, and the Accessibility API to move and resize other apps' windows. No third-party dependencies.

The app is signed with a stable self-signed certificate, so the Accessibility permission survives rebuilds.

## Behaviour

### Snapping

1. The user starts dragging a window.
2. While Shift is held, the zones of the display under the pointer appear, and the zone under the pointer is highlighted. Shift may be pressed before or during the drag.
3. Releasing the mouse over a zone moves and resizes the window to fill it.
4. Releasing Shift, or pressing Escape, hides the zones and leaves the window where it was dropped.

A drag counts as a window drag only if the window's position changes while the mouse button is down. Selecting text or dragging a file with Shift held shows nothing.

### Editor

Opened from the menu bar, for the display the user picks. Zones are freeform: they can sit anywhere, overlap, and be any size above the minimum.

- Start from a template: the built-in ones (columns, rows, grid, a large centre zone with sides, one zone) or ones the user saved. The template menu shows the name of the template the zones match, or "Custom" once they have been edited.
- "New template" saves the current zones under a name. Names must be unique and not empty. A saved template can be renamed from the template menu. Saved templates are stored immediately, are shared by all displays, and are kept even if the editor is cancelled.
- Click a zone to select it. Drag it to move it; drag an edge or corner to resize it.
- Edges stick to the screen edges and to other zones' edges within 8 points. Holding Option turns this off.
- Add a new zone, or delete the selected one (at least one always remains).
- Set the gap between zones. It is applied when drawing and snapping, not stored in the zone rectangles.
- Save, or cancel and keep the previous layout.

Zones always stay on screen. Zones are stacked in list order, shown as numbers in the editor: a higher number sits on top. Where zones overlap, the topmost zone under the pointer is the one selected in the editor and snapped to when dropping a window. The Order menu changes the selected zone's place (to front, forward, backward, to back), and Command-click selects the next zone down at the pointer, so a covered zone can still be reached.

### Displays

Each display is identified by its UUID and keeps its own layout, including after being disconnected and reconnected. A display seen for the first time gets a three-column layout.

## Storage

`~/Library/Application Support/MacPowerZones/layouts.json` holds a format version, the gap, and a layout for each display UUID. A zone is a rectangle expressed as fractions (0 to 1) of the display's visible frame, so it survives resolution, menu bar and Dock changes.

## Components

| Unit | Job | Depends on |
|---|---|---|
| ZoneModel | Add, remove, move, resize, snap, templates, hit testing. Pure Swift. | nothing |
| LayoutStore | Load and save layouts | ZoneModel |
| DisplayRegistry | List displays, their UUIDs and visible frames; convert between AppKit and Accessibility coordinates | AppKit |
| DragMonitor | Watch global mouse, Shift and Escape events; report drag start, move and drop | WindowController |
| WindowController | Find the window under the pointer, read and set its frame | Accessibility API |
| Overlay | Click-through panels that draw zones | ZoneModel, DisplayRegistry |
| Editor | Full-screen editing surface for one display | ZoneModel, LayoutStore |
| AppShell | Menu bar item, permission status, launch at login | all of the above |

ZoneModel and LayoutStore live in a library target so they can be tested without a running app.

## Errors and edge cases

- **No Accessibility permission:** snapping stays off. The menu shows why and links to the System Settings pane. The app notices when permission is granted, without a restart.
- **Window refuses the zone size:** it is placed at the zone's top-left corner at whatever size it accepts.
- **Window cannot be moved** (full screen, some system dialogs): ignored.
- **Damaged layout file:** renamed to `layouts.json.bak` and replaced with the default.
- **Display change during a drag:** the drag is cancelled.
- **macOS drag-to-edge tiling:** may compete with snapping. The README says how to turn it off. The app does not change the setting.

## Testing

Automated tests: templates, add and remove, move and resize limits, edge snapping, overlapping hit testing, coordinate conversion, saving and loading, damaged-file recovery.

Manual checklist: Shift pressed before and during a drag; Escape; text selection with Shift held; a window with a minimum size (System Settings); permission granted while running; editor move, resize, overlap, save and cancel; a second display connected, disconnected and reconnected.

## Done when

Dragging a window with Shift on either of two displays snaps it into that display's zones, and layouts edited in the editor are still there after quitting and reopening the app.
