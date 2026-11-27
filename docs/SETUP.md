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

1. builds a release binary and wraps it in `.build/PowerBar.app` with its icon (ad-hoc signed),
2. quits a running PowerBar, if there is one,
3. copies the bundle to `~/Applications/PowerBar.app`,
4. opens it.

On its first launch PowerBar registers itself as a login item through `SMAppService`, so it opens at every login. The **Open at Login** menu item turns that off and on. Later launches never re-enable it, so the user's choice sticks.

Re-running `make install` is safe; it replaces the running copy.

To install from a release instead, download the zip from https://github.com/juljus/powerbar/releases/latest, unzip it and move `PowerBar.app` to `/Applications` or `~/Applications`. The app is not notarized, so the user has to approve it once under **System Settings › Privacy & Security › Open Anyway**. Leave that step to the user: removing the quarantine attribute with `xattr` skips a security check they should decide on.

## 4. Verify

```sh
pgrep -x PowerBar
~/Applications/PowerBar.app/Contents/MacOS/PowerBar --login-item-status
```

Expected: a process ID, then `enabled`. `requiresApproval` means macOS wants the user to allow it under **System Settings › General › Login Items**; `notRegistered` means the user turned Open at Login off.

To check the data without opening the menu, render the dropdown to an image:

```sh
make screenshot          # samples for 2 min, writes docs/dropdown.png
```

Expected: the image shows a watt figure, a battery percentage and filled charts. A red error message in the image names the sensor that failed (see Troubleshooting).

## 5. Uninstall

```sh
make uninstall
```

This quits PowerBar, removes its login item and deletes `~/Applications/PowerBar.app`. The history cache in `~/Library/Caches/PowerBar` and the preferences (`defaults delete com.juljus.powerbar`) can be removed by hand.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Build fails with `plugin for module 'SwiftUIMacros' not found` | Building with the Command Line Tools | Build through `make`, or set `DEVELOPER_DIR` to Xcode as in step 1 |
| Menu bar shows `--` in red | An SMC read failed | Open the menu; the error names the key. Only Apple Silicon MacBooks are supported: desktops have no battery keys (`B0AC`, `B0AV`) |
| Red number, battery gauge error in the menu | `AppleSmartBattery` could not be read | Check with `ioreg -rc AppleSmartBattery` (step 1) |
| "Cannot read the power history" | `/private/var/db/powerlog` is missing or unreadable | Check with `ls /private/var/db/powerlog/Library/BatteryLife` |
| Nothing in the menu bar after install | The menu bar is full and macOS hid the item | Quit other menu bar apps, or check `pgrep -x PowerBar` from step 4 |
| Doesn't open at login | Open at Login is off or awaiting approval | Run `--login-item-status` from step 4 and follow its meaning |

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
| `Sources/PowerBar` | The AppKit status item, the SwiftUI dropdown and charts, the login item, and the command-line flags below |
| `Tests/PowerCoreTests` | Swift Testing suites for `PowerCore` |
| `Resources` | `Info.plist` and `AppIcon.icns` |
| `scripts/make-icon.swift` | Renders `AppIcon.icns` |

### Command-line flags

The app binary is `PowerBar.app/Contents/MacOS/PowerBar`. Without flags it runs as the menu bar app.

| Flag | Does |
|---|---|
| `--snapshot <file.png> [seconds]` | Samples for `seconds` (default 30), renders the dropdown to a PNG and exits |
| `--login-item-status` | Prints `enabled`, `notRegistered` or `requiresApproval` |
| `--unregister-login-item` | Removes the login item |

### Make targets

| Target | Does |
|---|---|
| `make test` | Runs the unit tests |
| `make build` | Release build of the binary |
| `make bundle` | Builds and wraps it in `.build/PowerBar.app` |
| `make install` | Installs to `~/Applications` and opens it |
| `make stop` | Quits PowerBar |
| `make uninstall` | Quits PowerBar, removes its login item and deletes the app |
| `make screenshot` | Renders the dropdown with live data to `docs/dropdown.png` |
| `make icon` | Regenerates `Resources/AppIcon.icns` |
| `make release` | Tests, bundles and zips the app, then publishes it as GitHub release `v<CFBundleShortVersionString>` |

### Releasing

1. Bump `CFBundleShortVersionString` (and `CFBundleVersion`) in `Resources/Info.plist`, commit and push `main`.
2. Run `make release`. It refuses to run with uncommitted changes or unpushed commits.

Releases are ad-hoc signed and not notarized: notarization needs a paid Apple Developer ID.
