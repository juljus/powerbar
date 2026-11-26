# PowerBar

A macOS menu bar app that shows how many watts your Mac draws right now, and where the energy went over the last day and week.

<img src="docs/dropdown.png" width="300" alt="The PowerBar dropdown: live system draw, charger and battery state, a two-minute live chart, and 24 hour, hour-of-day and per-day history charts">

The menu bar shows the total system draw, updated every second. It turns orange when the Mac drains its battery even though a charger is connected (a weak USB charger, for example), and red when a sensor can't be read.

## What it shows

- **System draw, battery flow and charger input**, read from the SMC once per second, which is as often as the SMC refreshes them.
- **A live chart** of the last two minutes.
- **History** from macOS's own power log: energy used today, the last 24 hours in 10-minute means, an hour-of-day profile over the last 7 days, and energy per day.

Hover any chart for the exact value.

### Where the numbers come from

| Figure | Source | Refresh |
|---|---|---|
| System draw | SMC key `PSTR` | 1 s |
| Charger input | SMC key `PDTR` | 1 s |
| Battery flow | SMC keys `B0AC` × `B0AV` (current × voltage) | 1 s |
| Battery %, charger rating and name | `AppleSmartBattery` in the IORegistry | when the battery gauge publishes, every 60 s on battery |
| History | `/private/var/db/powerlog` (the log behind System Settings › Battery) | minutes |

Until the battery gauge has caught up with a charger you just plugged in, the charger's rating shows a loading indicator instead of a stale value.

PowerBar needs no root, helper tool or kernel extension: the SMC user client and the power log are readable by a normal user.

## Requirements

- Apple Silicon Mac with a battery (MacBook Air or MacBook Pro)
- macOS 14 or later
- Xcode, for building (SwiftUI's macros don't ship with the Command Line Tools alone)

## Install

```sh
git clone https://github.com/<you>/powerbar.git
cd powerbar
make install
```

This builds a release bundle, copies it to `~/Applications/PowerBar.app`, and registers a LaunchAgent so it starts at login and restarts if it crashes. Quitting from the menu stops it until the next login.

To remove it:

```sh
make uninstall
```

## Development

```sh
make test         # unit tests (Swift Testing)
make build        # release build
make screenshot   # renders the dropdown with live data to docs/dropdown.png
```

`PowerCore` holds everything testable: SMC decoding, battery gauge parsing, power log reading and history aggregation. `PowerBar` is the AppKit and SwiftUI shell around it.

## License

MIT
