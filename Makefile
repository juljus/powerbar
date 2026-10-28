TESTING_FW := /Library/Developer/CommandLineTools/Library/Developer/Frameworks
TESTING_LIB := /Library/Developer/CommandLineTools/Library/Developer/usr/lib
TEST_FLAGS := -Xswiftc -F$(TESTING_FW) -Xlinker -F$(TESTING_FW) \
	-Xlinker -rpath -Xlinker $(TESTING_FW) -Xlinker -rpath -Xlinker $(TESTING_LIB)

LABEL := com.juljus.powerbar
APP := $(HOME)/Applications/PowerBar.app
AGENT := $(HOME)/Library/LaunchAgents/$(LABEL).plist
DOMAIN := gui/$(shell id -u)
BUNDLE := .build/PowerBar.app

.PHONY: test build bundle install uninstall stop

test:
	swift test $(TEST_FLAGS)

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
