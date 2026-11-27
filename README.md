# PowerBar

See how much power your Mac uses, right in the menu bar.

<img src="docs/dropdown.png" width="300" alt="The PowerBar dropdown with the current power draw, battery state and usage charts">

PowerBar shows your Mac's power draw in watts, updated every second. Click it for a live chart, your battery and charger status, and how much energy you used today and over the last week.

The number turns orange if your battery is draining even though a charger is plugged in, which usually means the charger is too weak.

## Requirements

A MacBook with Apple Silicon, running macOS 14 or later.

## Install

There are two ways to install PowerBar.

### Download

1. Download `PowerBar-<version>.zip` from the [latest release](https://github.com/juljus/powerbar/releases/latest) and unzip it.
2. Move `PowerBar.app` to your Applications folder and open it.
3. macOS will say it can't verify the app, because it isn't notarized by Apple. Click **Done**, then go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**. You only need to do this once.

### Build from source

You need Xcode installed.

```sh
git clone https://github.com/juljus/powerbar.git
cd powerbar
make install
```

Either way, PowerBar opens at login from then on. You can turn that off with **Open at Login** in its menu.

To remove it, turn off **Open at Login**, quit PowerBar and delete the app. If you built it from source, `make uninstall` does all of that.

For detailed setup, verification and troubleshooting (written so a coding agent can follow it), see [docs/SETUP.md](docs/SETUP.md).

## License

MIT
