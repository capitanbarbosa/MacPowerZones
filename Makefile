.PHONY: test package install run clean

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
	cp ".build/release/$(APP)" "$(BUNDLE)/Contents/MacOS/$(APP)"
	codesign --force --sign "$(SIGN_IDENTITY)" "$(BUNDLE)"

install: package
	pkill -x "$(APP)" || true
	rm -rf "$(INSTALL_APP)"
	cp -R "$(BUNDLE)" "$(INSTALL_APP)"

run: install
	open "$(INSTALL_APP)"

clean:
	rm -rf .build "$(BUNDLE)"
