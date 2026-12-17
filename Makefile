.PHONY: test package install run release clean

APP := MacPowerZones
BUNDLE := Mac Power Zones.app
SIGN_IDENTITY ?= ActiveMenuBar Local Development
INSTALL_APP := /Applications/$(BUNDLE)

test:
	swift test

package:
	swift build -c release
	mkdir -p "$(BUNDLE)/Contents/MacOS"
	cp Info.plist "$(BUNDLE)/Contents/Info.plist"
	mkdir -p "$(BUNDLE)/Contents/Resources"
	cp Resources/AppIcon.icns "$(BUNDLE)/Contents/Resources/AppIcon.icns"
	cp ".build/release/$(APP)" "$(BUNDLE)/Contents/MacOS/$(APP)"
	codesign --force --sign "$(SIGN_IDENTITY)" "$(BUNDLE)"

install: package
	pkill -x "$(APP)" || true
	rm -rf "$(INSTALL_APP)"
	cp -R "$(BUNDLE)" "$(INSTALL_APP)"

run: install
	open "$(INSTALL_APP)"

# Needs a Developer ID certificate and a notarytool profile: make release NOTARY_PROFILE=name
release:
	./release.sh all

clean:
	rm -rf .build "$(BUNDLE)"
