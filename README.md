# PowerBar

See how much power your Mac uses, right in the menu bar.

<img src="docs/dropdown.png" width="300" alt="The PowerBar dropdown with the current power draw, battery state and usage charts">

PowerBar shows your Mac's power draw in watts, updated every second. Click it for a live chart, your battery and charger status, and how much energy you used today and over the last week.

The number turns orange if your battery is draining even though a charger is plugged in, which usually means the charger is too weak.

## Requirements

- A MacBook with Apple Silicon
- macOS 14 or later
- Xcode

## Install

```sh
git clone https://github.com/juljus/powerbar.git
cd powerbar
make install
```

PowerBar starts automatically when you log in. To remove it, run `make uninstall`.

For detailed setup, verification and troubleshooting (written so a coding agent can follow it), see [docs/SETUP.md](docs/SETUP.md).

## License

MIT
