.PHONY: test package install run clean

APP := FancyZonesMac
SIGN_IDENTITY ?= ActiveMenuBar Local Development
INSTALL_APP := /Applications/$(APP).app

test:
	swift test

package:
	swift build -c release
	mkdir -p "$(APP).app/Contents/MacOS"
	cp Info.plist "$(APP).app/Contents/Info.plist"
	cp ".build/release/$(APP)" "$(APP).app/Contents/MacOS/$(APP)"
	codesign --force --sign "$(SIGN_IDENTITY)" "$(APP).app"

install: package
	pkill -x "$(APP)" || true
	rm -rf "$(INSTALL_APP)"
	cp -R "$(APP).app" "$(INSTALL_APP)"

run: install
	open "$(INSTALL_APP)"

clean:
	rm -rf .build "$(APP).app"
