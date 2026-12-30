# LarkA1Bar

A lightweight, native macOS menu bar app for the **Hollyland Lark A1** wireless microphone system (`VID 0x3547`, `PID 0x0407`).

Hollyland's official LarkSound / HollyAudio companion app is mobile-only (iOS & Android). **LarkA1Bar** talks directly to the Lark A1 USB-C receiver over its USB HID interface using Apple's native `IOKit` and `AppKit` frameworks — with zero third-party dependencies.

## Features

- **Live Battery Readout in the Menu Bar:** Shows connected transmitters (TX 1 & TX 2) directly in the top bar (e.g., `29% · 3%`), polling every 5 seconds.
- **Low-Battery Highlighting:** Percentages automatically turn **orange** at ≤ 20% and **red** at ≤ 10%.
- **Hardware Controls from the Dropdown:**
  - Per-transmitter **Mute** toggle (click any online transmitter)
  - **Noise Cancellation:** Off / Weak / Medium / Strong
  - **Gain:** Levels 1–6
  - **Tone / EQ:** Overcast / Bright / Balance
  - **Reverb:** Off / Level 1 / Level 2 / Level 3
  - **Transmitter LEDs:** On / Off
- **Launch at Login:** Toggleable right from the menu (manages a user `LaunchAgent`).
- **Auto-Recovery:** Safely handles unplugging and replugging the USB-C receiver.

## Requirements

- macOS 13.0 or later (Apple Silicon or Intel)
- Hollyland Lark A1 USB-C receiver (`VID 0x3547`, `PID 0x0407`)

## Installation

### Option 1: Download Prebuilt Release (Apple Silicon)
1. Download `LarkA1Bar-v1.0.0.zip` from the [Releases](https://github.com/bahadorq/lark-a1-bar/releases) page.
2. Unzip and move `LarkA1Bar.app` into `/Applications`.
3. Because the app is ad-hoc signed (not notarized with an Apple Developer ID), remove the quarantine flag once before opening:
   ```bash
   xattr -cr /Applications/LarkA1Bar.app
   open /Applications/LarkA1Bar.app
   ```

### Option 2: Build from Source
Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/bahadorq/lark-a1-bar.git
cd lark-a1-bar
./build.sh --install
open /Applications/LarkA1Bar.app
```

## Notes

- **Menu Bar Managers (Ice / Bartender):** If you don't see the icon immediately, check your menu bar manager's hidden section and `⌘`-drag **LarkA1Bar** into the visible area.
- **Mono vs. Stereo Mode:** The Lark A1 defaults to Mono (both mics mixed into Inputs 1 & 2). To record TX 1 and TX 2 on separate tracks (Input 1 = TX 1, Input 2 = TX 2), switch to Stereo once in the mobile LarkSound/HollyAudio app — the receiver remembers the setting when plugged back into your Mac.

## Credits

- USB HID protocol (`05 03 AA|BB DD ... EF` 64-byte feature reports on Report ID `0x05`) documented by [Bugulet/hollyland-a1-pc-app](https://github.com/Bugulet/hollyland-a1-pc-app).

## License

MIT — see [LICENSE](LICENSE).
