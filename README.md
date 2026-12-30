# FNB58 Monitor

A native macOS app for the FNIRSI FNB58 and FNB-C2 USB testers. It connects over USB, or over Bluetooth LE for the FNB58, and needs no drivers or pairing.

This is an independent project, not affiliated with or endorsed by FNIRSI.

## Features

- **Live readings:** voltage, current, power, D+, D−, temperature, and load resistance
- **History charts:** voltage, current, power, data lines, and temperature, with ranges from 30 seconds to the full session
- **Recording:** stream every sample to a CSV file, or export a raw packet log
- **Session totals:** energy and charge, compared with what the tester counted
- **Stored groups:** read all the tester's groups at once, and switch the selected group from the Mac
- **Charger activity:** detected protocols, voltage steps up to the tester's 28 V range, and tester restarts
- **Packet inspector:** the latest decoded and raw frame of each type, with checksum counts
- **Command console:** send a raw command, with the length and checksum added for you
- **Appearance:** Auto, Light, and Dark, with a floating Liquid Glass sidebar on macOS 26 and later

## Connecting

- **FNB-C2:** connect its port marked **HID** to your Mac with a USB data cable. It has no Bluetooth.
- **FNB58:** turn on Bluetooth on the tester, or connect its PC port by USB.

Over USB the app reads up to 100 measurements a second. Totals and peaks use all of them, while charts and CSV files get about 10 averaged rows a second. USB carries measurements only, so stored groups, detected protocols, tester restarts, and the command console need an FNB58 over Bluetooth. The app only sends the commands that start the stream and keep it going.

To read a tester without opening the app, run `swift run fnblisten`. Add `--raw file.txt` to save the raw reports.

## Download

Tagged versions are published on the [Releases page](https://github.com/bucknova/FNB58-Monitor/releases) in two forms:

- **`FNB58-Monitor-AppleSilicon.dmg`:** smaller, for Macs with an M-series chip
- **`FNB58-Monitor-Universal.dmg`:** for both Apple Silicon and Intel Macs

Every push to `main` also builds both, available from that run's artifacts on the [Actions page](https://github.com/bucknova/FNB58-Monitor/actions) to anyone signed in to GitHub.

Open the DMG and drag the app to Applications. These builds are ad-hoc signed rather than signed with an Apple Developer ID, so macOS blocks them the first time. To open one, either:

- Try opening the app, then go to **System Settings > Privacy & Security** and choose **Open Anyway**.
- Or, if macOS says the app is damaged, remove the download flag in Terminal, but only for a copy you got from this repository:

```bash
xattr -dr com.apple.quarantine "/Applications/FNB58 Monitor.app"
```

When macOS asks for Bluetooth access, choose **Allow**, and turn on Bluetooth on your tester.

## Build from source

You need macOS 14 or later and the Xcode command line tools. Full Xcode isn't required. Liquid Glass needs a macOS 26 or later SDK.

```bash
git clone https://github.com/bucknova/FNB58-Monitor.git
```

```bash
cd FNB58-Monitor
```

```bash
./build-app.sh
```

This runs the protocol checks against recordings from a real tester, then creates a universal `dist/FNB58 Monitor.app` and both DMGs in `dist/`.

## Status

Tested on one FNB58 with firmware v1.15, on macOS 27.

| Area | Status |
|---|---|
| Live data, charts, and CSV recording | Tested on hardware |
| Listing groups, selecting a group, and trigger status | Tested on hardware |
| Automatic reconnect after a tester restart | Not yet tested in the app |
| Hover readouts, Reset session, and raw log export | Not yet tested on hardware |
| macOS 14 to 25 | Not tested |
| Intel Macs | Builds, not tested on an Intel Mac |
| Fast-charge trigger and release | Commands documented, available only through the console, untested |
| Clearing a stored group | Command documented, available only through the console, untested |
| Tester settings and other toolbox tools | No known remote command |
| USB connection, FNB-C2 and FNB58 | Live data read from an FNB-C2 (firmware v0.67), and close to the tester's own screen while charging at 9 V, 2 A. FNB58 over USB not tested |

Other FNIRSI models aren't supported. Over Bluetooth the app only connects to devices named `FNB58`. Over USB both supported models report the same name and IDs, so the app identifies them from the data they send.

## Known issues

- **No data after connecting:** rarely, the app may connect but receive no data. Quit and reopen it. This was seen once and hasn't been reproduced.
- **"Looking for your tester":** the tester only accepts one connection at a time, so close anything else connected to it, including another copy of this app.
- **Custom sidebar:** the native sidebar stays flush with the window on macOS 27, so the floating one is custom. It can't be resized by dragging its edge.
- **Not yet confirmed:** dragging the window and scrolling under the toolbar since the redesign.

If the no-data problem happens, this prints the app's Bluetooth log, which contains connection events and command bytes:

```bash
log show --last 1h --predicate 'subsystem == "local.fnb58monitor"'
```

[CHANGELOG.md](CHANGELOG.md) lists what changed in each version.

## Safety

The command console sends what you type to your tester. Two commands need real care, and neither has been tested:

- **`86` triggers fast charge** and can raise VBUS on anything connected, up to 20 V or more. Connect only a charger when experimenting.
- **`89` clears a stored group** and can permanently erase its totals.

The app asks you to confirm before sending anything from the console, but you use it at your own risk.

## Protocol

[docs/PROTOCOL.md](docs/PROTOCOL.md) documents the Bluetooth frame format, packets, and commands, and marks which were observed on hardware.

The notes come from captured traffic and from studying FNIRSI's legacy Android Bluetooth app for interoperability. This repository contains no FNIRSI code or app files. The serial number in the test recordings was replaced with a placeholder.

## Credits

These projects helped with early protocol research. No code was copied from them.

- [fnirsi-usb-tool](https://github.com/deadbeefcafe/fnirsi-usb-tool), for the USB format and its FNB-C2 support
- [OpenFNB58](https://github.com/yeckel/OpenFNB58)
- [FNB58_mqtt_forwarder](https://github.com/zhiyb/FNB58_mqtt_forwarder)
- [fnirsi-usb-power-data-logger](https://github.com/baryluk/fnirsi-usb-power-data-logger)
- [Article-Files](https://github.com/BoondockMark/Article-Files/tree/main/FNIRSI-FNB58)

## Licence

[MIT](LICENSE)
