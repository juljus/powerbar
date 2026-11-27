# SwiftUI's macros (such as @State) ship only with Xcode, not the Command Line Tools.
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

APP := $(HOME)/Applications/PowerBar.app
BUNDLE := .build/PowerBar.app
VERSION := $(shell /usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
ZIP := .build/PowerBar-$(VERSION).zip

.PHONY: test build bundle install uninstall stop screenshot icon release

test:
	swift test

build:
	swift build -c release --product PowerBar

bundle: build
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Resources
	cp Resources/Info.plist $(BUNDLE)/Contents/Info.plist
	cp Resources/AppIcon.icns $(BUNDLE)/Contents/Resources/AppIcon.icns
	cp "$$(swift build -c release --show-bin-path)/PowerBar" $(BUNDLE)/Contents/MacOS/PowerBar
	codesign --force --sign - $(BUNDLE)

# Quits a running PowerBar and waits until it is gone.
stop:
	pkill -x PowerBar || true
	while pgrep -x PowerBar >/dev/null; do sleep 0.1; done

# The app turns on opening at login itself on its first launch.
install: bundle stop
	mkdir -p "$(HOME)/Applications"
	rm -rf "$(APP)"
	cp -R $(BUNDLE) "$(APP)"
	open "$(APP)"

uninstall: stop
	if [ -x "$(APP)/Contents/MacOS/PowerBar" ]; then "$(APP)/Contents/MacOS/PowerBar" --unregister-login-item; fi
	rm -rf "$(APP)"

# Renders the dropdown with this Mac's live data after sampling for 2 min, so the live chart is full.
screenshot: build
	"$$(swift build -c release --show-bin-path)/PowerBar" --snapshot docs/dropdown.png 120

icon:
	swift scripts/make-icon.swift

# Publishes the bundle as GitHub release v$(VERSION); bump CFBundleShortVersionString first.
release: test bundle
	@git diff --quiet HEAD || { echo "commit your changes first"; exit 1; }
	@git fetch -q origin && [ "$$(git rev-parse HEAD)" = "$$(git rev-parse origin/main)" ] || { echo "push main first"; exit 1; }
	rm -f $(ZIP)
	ditto -c -k --keepParent $(BUNDLE) $(ZIP)
	gh release create v$(VERSION) $(ZIP) --target main --title "PowerBar $(VERSION)" --notes-file docs/release-notes.md --generate-notes
