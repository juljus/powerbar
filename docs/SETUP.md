# PowerBar setup guide

Step-by-step instructions for building, installing, verifying and removing PowerBar. Every step has a command and an expected result, so a coding agent can run it end to end.

## 1. Check prerequisites

| Requirement | Check | Expected |
|---|---|---|
| Apple Silicon | `uname -m` | `arm64` |
| macOS 14 or later | `sw_vers -productVersion` | `14.0` or higher |
| A battery | `ioreg -rc AppleSmartBattery \| head -1` | a line containing `AppleSmartBattery` |
| Xcode at the default path | `ls /Applications/Xcode.app/Contents/Developer` | the directory exists |
| Xcode license accepted | `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift --version` | prints a Swift version, no license prompt |

The Command Line Tools alone are not enough: SwiftUI's macros (such as `@State`) only ship with Xcode. The Makefile sets `DEVELOPER_DIR` to `/Applications/Xcode.app/Contents/Developer`. If Xcode lives somewhere else, pass it explicitly, for example `make install DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer`.

If the license isn't accepted yet, the user has to run `sudo xcodebuild -license accept`. It needs their password, so ask them to do it.

## 2. Build and test

```sh
make test
```

Expected: the last line reads `Test run with N tests in M suites passed`. Do not install if any test fails.

## 3. Install

```sh
make install
```

This:

1. builds a release binary and wraps it in `.build/PowerBar.app` (ad-hoc signed),
2. stops a running PowerBar, if there is one,
3. copies the bundle to `~/Applications/PowerBar.app`,
4. writes the LaunchAgent `~/Library/LaunchAgents/com.juljus.powerbar.plist` and loads it.

The LaunchAgent starts PowerBar at login and restarts it if it crashes. Choosing **Quit PowerBar** in the menu exits cleanly, so it stays stopped until the next login or the next `make install`.

Re-running `make install` is safe; it replaces the running copy.

## 4. Verify

```sh
launchctl print gui/$(id -u)/com.juljus.powerbar | grep -E '^\s*(state|pid) ='
```

Expected: `state = running` and a `pid`.

To check the data without opening the menu, render the dropdown to an image:

```sh
make screenshot          # samples for 2 min, writes docs/dropdown.png
```

Expected: the image shows a watt figure, a battery percentage and filled charts. A red error message in the image names the sensor that failed (see Troubleshooting).

## 5. Uninstall

```sh
make uninstall
```

This stops PowerBar and removes `~/Applications/PowerBar.app` and the LaunchAgent. The history cache in `~/Library/Caches/PowerBar` can be deleted by hand.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Build fails with `plugin for module 'SwiftUIMacros' not found` | Building with the Command Line Tools | Build through `make`, or set `DEVELOPER_DIR` to Xcode as in step 1 |
| Menu bar shows `--` in red | An SMC read failed | Open the menu; the error names the key. Only Apple Silicon MacBooks are supported: desktops have no battery keys (`B0AC`, `B0AV`) |
| Red number, battery gauge error in the menu | `AppleSmartBattery` could not be read | Check with `ioreg -rc AppleSmartBattery` (step 1) |
| "Cannot read the power history" | `/private/var/db/powerlog` is missing or unreadable | Check with `ls /private/var/db/powerlog/Library/BatteryLife` |
| Nothing in the menu bar after install | The menu bar is full and macOS hid the item | Quit other menu bar apps, or check the `launchctl print` output from step 4 |

## How it works

### Data sources

| Figure | Source | Refresh |
|---|---|---|
| System draw | SMC key `PSTR` (float) | 1 s |
| Charger input | SMC key `PDTR` (float); above 0.5 W counts as connected | 1 s |
| Battery flow | SMC keys `B0AC` (signed mA) × `B0AV` (mV) | 1 s |
| Battery %, charger rating and name | `AppleSmartBattery` IORegistry entry | when the gauge publishes, every 60 s on battery |
| History | SQLite power log in `/private/var/db/powerlog/Library/BatteryLife` | minutes |

The SMC refreshes its power keys once per second, so PowerBar reads everything on a single 1 s tick. The three live watt figures are averaged over 3 s. Charger presence uses the newest reading, so plugging in or out shows on the next tick. If the SMC sees a charger before the gauge has published its details, the rating shows a loading indicator.

No root, helper tool or kernel extension is needed.

### Code layout

| Path | Contents |
|---|---|
| `Sources/PowerCore` | Everything testable: SMC access and decoding, gauge parsing, power log reading, history aggregation, formatting |
| `Sources/PowerBar` | The AppKit status item and the SwiftUI dropdown and charts, plus `--snapshot` rendering |
| `Tests/PowerCoreTests` | Swift Testing suites for `PowerCore` |
| `Resources` | `Info.plist` and the LaunchAgent template |

### Make targets

| Target | Does |
|---|---|
| `make test` | Runs the unit tests |
| `make build` | Release build of the binary |
| `make bundle` | Builds and wraps it in `.build/PowerBar.app` |
| `make install` | Installs to `~/Applications` and loads the LaunchAgent |
| `make stop` | Unloads the LaunchAgent, which quits PowerBar |
| `make uninstall` | Stops and removes the app and the LaunchAgent |
| `make screenshot` | Renders the dropdown with live data to `docs/dropdown.png` |
