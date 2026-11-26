# SwiftUI's macros (such as @State) ship only with Xcode, not the Command Line Tools.
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

LABEL := com.juljus.powerbar
APP := $(HOME)/Applications/PowerBar.app
AGENT := $(HOME)/Library/LaunchAgents/$(LABEL).plist
DOMAIN := gui/$(shell id -u)
BUNDLE := .build/PowerBar.app

.PHONY: test build bundle install uninstall stop screenshot

test:
	swift test

build:
	swift build -c release --product PowerBar

bundle: build
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS
	cp Resources/Info.plist $(BUNDLE)/Contents/Info.plist
	cp "$$(swift build -c release --show-bin-path)/PowerBar" $(BUNDLE)/Contents/MacOS/PowerBar
	codesign --force --sign - $(BUNDLE)

# Unloads the agent, which also quits a running PowerBar; bootout can return before the job is gone.
stop:
	if launchctl print $(DOMAIN)/$(LABEL) >/dev/null 2>&1; then launchctl bootout $(DOMAIN)/$(LABEL); fi
	while launchctl print $(DOMAIN)/$(LABEL) >/dev/null 2>&1; do sleep 0.1; done

install: bundle stop
	mkdir -p "$(HOME)/Applications" "$(HOME)/Library/LaunchAgents"
	rm -rf "$(APP)"
	cp -R $(BUNDLE) "$(APP)"
	sed 's|@APP@|$(APP)|' Resources/$(LABEL).plist > "$(AGENT)"
	launchctl bootstrap $(DOMAIN) "$(AGENT)"

uninstall: stop
	rm -rf "$(APP)" "$(AGENT)"

# Renders the dropdown with this Mac's live data after sampling for 2 min, so the live chart is full.
screenshot: build
	"$$(swift build -c release --show-bin-path)/PowerBar" --snapshot docs/dropdown.png 120
