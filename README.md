# Mac Power Zones

**A FancyZones alternative for Mac: a free window manager with custom snap layouts.**

Missed [PowerToys FancyZones](https://learn.microsoft.com/windows/powertoys/fancyzones) after switching to macOS? Mac Power Zones brings the same idea to your Mac. Hold **Shift**, drag a window, and drop it into a zone you drew yourself. It works on ultrawide and multi-monitor setups, and it lives in your menu bar.

[**Download for macOS**](https://github.com/capitanbarbosa/MacPowerZones/releases/latest) · macOS 14 or later · Apple silicon and Intel · signed and notarized

> Mac Power Zones is an independent project. It is not made by, or affiliated with, Microsoft or the PowerToys team. "PowerToys" and "FancyZones" are Microsoft names, used here only to describe what this app is similar to.

## What it does

- **Shift-drag window snapping.** Hold Shift while you drag a window and your zones appear. Drop the window on one and it snaps to size.
- **Linked shared-edge resizing.** Resize an edge of a snapped window and neighboring windows sharing that border resize along with it (preserving the configured gap) without altering your saved layout. Hold **⌥ Option** to resize just one window.
- **Restore size on unsnap.** Drag a snapped window out of its zone without holding Shift and it returns to its pre-snap size under the pointer.
- **Custom zone layouts.** Draw the zones yourself in a visual editor with live `px` and `%` readouts, or start from a template: columns, rows, a grid, a large centre zone, or adaptive ultrawide **`16:9 + Side` / `Side + 16:9`** presets.
- **Shared-edge resizing in the editor.** Dragging a shared border between adjacent zones resizes neighboring zones together. Hold **⌥ Option** for free single-zone resize without snapping.
- **Overlapping zones.** Unlike plain grid tiling, zones can overlap. Drag a zone to move it and drag its edges or corners to resize it.
- **Stacking order.** Choose which zone sits on top. The numbers on the zones show the order, and a window dropped on an overlap goes to the topmost zone.
- **Multi-monitor layouts.** Every display keeps its own layout, so a laptop screen and an ultrawide monitor can look different.
- **Saved templates.** Save your own layouts by name, rename them, and reuse them.
- **Adjustable gap.** Set the space between windows, from none to 32 points.
- **Menu bar app.** No Dock icon, with an optional Launch at Login.
- **Native and light.** Written in Swift with AppKit and SwiftUI. No Electron, no background services.

## Install

1. Download the latest `.dmg` from the [Releases](https://github.com/capitanbarbosa/MacPowerZones/releases/latest) page.
2. Open it and drag **Mac Power Zones** to Applications.
3. Launch it. A zones icon appears in your menu bar.
4. When macOS asks, allow it in **System Settings → Privacy & Security → Accessibility**. This is how any window manager moves other apps' windows. Snapping starts as soon as you allow it, with no restart.

## How to use it

1. Click the menu bar icon and choose **Edit Zones on …** for the display you want.
2. Pick a template, or press **New zone** and drag the zones where you want them.
3. Press **Save**.
4. Drag any window by its title bar, hold **Shift**, and drop it on a zone.

Press **Escape** or let go of Shift mid-drag to cancel the snap.

**Editor tips**

| To do this | Do this |
| --- | --- |
| Move a zone | Drag it |
| Resize shared edges together | Drag an edge or a round corner handle |
| Free single-zone resize / skip snapping | Hold ⌥ while dragging |
| Select a zone underneath another | ⌘-click, and repeat to cycle through the stack |
| Change stacking | Use the **Order** menu: bring to front, forward, backward, send to back |
| Pick an ultrawide 16:9 split | Open the template menu and choose **16:9 + Side** or **Side + 16:9** |
| Save your own template | Press **New template** and give it a name |
| Rename a template | Open the template menu and choose **Rename …** |

If macOS's built-in tiling gets in the way, turn off **System Settings → Desktop & Dock → Drag windows to screen edges to tile**.

## FAQ

**Is this the same as PowerToys FancyZones?**
No. It is a separate app built for macOS that follows the same idea: custom zones, and Shift to snap a window into one. It does not share code with PowerToys, and it is not a port.

**Does PowerToys run on Mac?**
No, PowerToys is Windows only. Mac Power Zones is meant for people who want a similar window layout tool on macOS.

**How is it different from Rectangle, Magnet or Moom?**
Those mostly snap windows to fixed halves, thirds and quarters, using shortcuts or screen edges. Mac Power Zones snaps to zones you draw, and they can be any size and can overlap, like FancyZones.

**Does it work on ultrawide and multi-monitor setups?**
Yes. Each display has its own layout, and the layouts come back when you reconnect a monitor.

**Why does it need Accessibility permission?**
macOS only lets an app move and resize other apps' windows with this permission. Mac Power Zones uses it for nothing else, and it sends no data anywhere.

**Where is my data stored?**
In `~/Library/Application Support/MacPowerZones/layouts.json`. Delete the file to reset everything.

**Can I snap with a keyboard shortcut?**
Not yet. Version 0.1 snaps by Shift-drag only.

## Build from source

You need macOS 14 or later and Xcode with Swift 5.9 or newer.

```bash
make test      # run the unit tests
make run       # build and open a local copy
make install   # install into /Applications
```

## Releasing

```bash
NOTARY_PROFILE=<notarytool profile> make release
```

Builds a universal app, signs it with your Developer ID Application certificate, notarizes the DMG and writes it to `dist/`.

<details>
<summary>Manual test checklist</summary>

- [ ] Grant Accessibility while the app is running: snapping starts without a restart.
- [ ] Shift pressed before a drag, and during a drag.
- [ ] Release Shift, and press Escape, during a drag: the window is not snapped.
- [ ] Shift-select text: no zones appear.
- [ ] Resize a window with Shift held: no zones appear.
- [ ] Linked resize: snap two windows side-by-side, resize their shared edge normally (both resize together preserving gap); hold ⌥ Option while resizing (only the dragged window resizes).
- [ ] Unsnap restore: drag a snapped window away without Shift (restores its pre-snap size under the pointer).
- [ ] Editor shared-edge resize & live readout: pick **16:9 + Side**, verify `px` and `%` readouts update while dragging the divider, and hold ⌥ Option for free single-zone resize.
- [ ] Snap System Settings into a small zone: it sits at the zone's top-left.
- [ ] Templates: the menu shows the name of the template you picked and says Custom after an edit; New template saves one; Rename works; names that are empty or already used are refused; saved templates are still there after quitting.
- [ ] Editor: template, new zone, drag a zone, resize by an edge and a corner, overlap two zones, change the order, delete, change gap, Save; then change and Cancel.
- [ ] Overlapping zones: dropping a window on the overlap picks the topmost zone; after changing the order with the Order menu, it picks the new topmost.
- [ ] ⌘-click on an overlap selects the zone underneath, and repeating cycles through them.
- [ ] Quit and reopen: layouts are still there.
- [ ] Connect a second display, give it its own layout, disconnect, reconnect.

</details>

## Keywords

FancyZones for Mac, FancyZones alternative for macOS, PowerToys for Mac, PowerToys alternative for macOS, macOS window manager, window snapping for Mac, window tiling for Mac, custom snap layouts, snap assist for Mac, ultrawide monitor window manager, multi-monitor window management, Shift-drag window snapping, menu bar app.
