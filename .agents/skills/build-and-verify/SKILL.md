---
name: build-and-verify
description: >-
  Build, verify, and locally install Mac Power Zones on macOS, including when
  only Xcode Command Line Tools are available (no XCTest). Use when validating
  changes, running core checks, or packaging the app bundle.
---

# Build and Verify Mac Power Zones

## 1. Run Core Logic Verification

If full Xcode is installed:

```bash
make test
```

If only Command Line Tools are installed (`XCTest` missing), compile and run a temporary assertion script directly against `MacPowerZonesCore`:

```bash
swiftc Sources/MacPowerZonesCore/*.swift /path/to/main.swift -o /tmp/mpz_verify && /tmp/mpz_verify
rm -f /tmp/mpz_verify /path/to/main.swift
```

Be sure any new pure-Swift behavior also has matching XCTest coverage in `Tests/MacPowerZonesCoreTests/`.

## 2. Package the App Bundle

For local unsigned/ad-hoc testing:

```bash
make package SIGN_IDENTITY="-"
```

## 3. Reinstall Locally

```bash
pkill -x MacPowerZones 2>/dev/null || true
rm -rf "/Applications/Mac Power Zones.app"
cp -R "Mac Power Zones.app" "/Applications/"
open "/Applications/Mac Power Zones.app"
```

Remind the user to re-toggle **System Settings → Privacy & Security → Accessibility** if the app was re-signed ad-hoc.
