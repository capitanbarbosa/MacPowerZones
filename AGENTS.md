# Mac Power Zones — Agent Guidelines

## Architecture

Mac Power Zones is a native macOS 14+ Swift Package Manager app (`swift-tools-version: 5.9`):

- **`Sources/MacPowerZonesCore/`** — Pure Swift geometry, layout, template, persistence, and drag-tracking logic.
  - Keep this target **free of `AppKit` and `ApplicationServices` imports** so it stays portable and unit-testable.
  - `Zones.swift`: `FracRect`, `ZoneLayout` (normalized `[0, 1]` coordinates, stacking order).
  - `ZoneEditing.swift`: `Edges`, single-zone `dragged(...)`, and shared-edge `resizingShared(...)`.
  - `LinkedResize.swift`: Pure geometry for detecting moved edges, finding adjacent windows across `gap`, and computing neighbor frames.
  - `DragTracker.swift`: Distinguishes `isMoving` (shows snap overlay with Shift) vs `isResizing`.
  - `Templates.swift`: Built-in templates, custom template management, and adaptive `ultrawide16x9(aspectRatio:mainOnLeft:)`.
  - `Geometry.swift`: `frame(of:in:gap:)` and `flip(_:primaryHeight:)`.
  - `LayoutStore.swift`: JSON persistence at `~/Library/Application Support/MacPowerZones/layouts.json`.
- **`Sources/MacPowerZones/`** — AppKit/SwiftUI menu bar app and Accessibility integration.
  - `AppDelegate.swift`: Status item, menu, Accessibility polling, login item, display/wake listeners.
  - `DragMonitor.swift`: Global event monitor for Shift-drag snapping, live linked window resizing, and unsnap size restore.
  - `WindowController.swift`: `AXUIElement` helpers (`window(at:)`, `onScreenWindows(excluding:)`, `frame(of:)`, `setFrame`, `fastSetFrame`).
  - `Editor.swift`: Full-screen translucent zone editor with shared-edge dragging, live `px / %` readout, and template toolbar.
  - `Overlay.swift`: Non-activating borderless panel showing zones during Shift-drag.
  - `Displays.swift`: Display enumeration and UUID identification.
- **`Tests/MacPowerZonesCoreTests/`** — XCTest unit tests for `MacPowerZonesCore`.

## Conventions & Invariants

1. **Coordinate systems:**
   - `MacPowerZonesCore` uses **top-left origin** normalized fractions (`y` down, `0...1`).
   - AppKit uses **bottom-left origin** (`y` up); Accessibility (`AXUIElement`) uses **top-left origin** (`y` down).
   - Always convert at the boundary using `Geometry.flip(_:primaryHeight:)` with `Display.primaryHeight`.
2. **Saved layouts remain untouched during live window resizing:**
   - Resizing real windows must not mutate `config.layouts` or `config.templates` on disk.
3. **Avoid SwiftUI macro syntax that requires Xcode plugins:**
   - Keep views compatible with Command Line Tools builds (prefer `ObservableObject` / `@ObservedObject` over SwiftUI macros if editing from CLT).
4. **Keep AX IPC off hot paths:**
   - Filter candidate PIDs with `CGWindowListCopyWindowInfo` before querying `AXUIElementCopyAttributeValue` and always set a short `AXUIElementSetMessagingTimeout` (e.g., `0.15s`).
   - Throttle live linked-resize updates during `.leftMouseDragged` (~60 Hz).
5. **Modifier semantics:**
   - `Shift` + drag window: show zone overlay and snap on release.
   - `⌥ Option` in editor: skip snapping and linked shared-edge resizing.
   - `⌥ Option` during live window resize: disable linked neighbor resizing for that drag.

## Build & Verification

- With full Xcode:
  ```bash
  make test
  make package
  ```
- With Command Line Tools only (no `XCTest`):
  ```bash
  make package SIGN_IDENTITY="-"
  ```
  Verify `MacPowerZonesCore` changes using a temporary `main.swift` compiled directly with `swiftc Sources/MacPowerZonesCore/*.swift <scratch>/main.swift`.
- Note: ad-hoc re-signing (`SIGN_IDENTITY="-"`) creates a new code identity, so macOS may require re-enabling Accessibility permission after reinstalling `/Applications/Mac Power Zones.app`.
