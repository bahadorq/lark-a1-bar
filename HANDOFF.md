# HANDOFF — LarkA1Bar

## Project Overview
Lightweight native macOS menu bar app (`LarkA1Bar.app`) for the **Hollyland Lark A1** USB-C wireless microphone receiver (`VID 0x3547`, `PID 0x0407`). Displays live battery levels for connected transmitters (TX 1 / TX 2) directly in the macOS menu bar and provides quick controls for mute, noise cancellation, gain, tone, reverb, LEDs, and Launch at Login.

## Current Status
- **Status:** Working v1.0.0 installed at `/Applications/LarkA1Bar.app`, running, and published publicly on GitHub: https://github.com/bahadorq/lark-a1-bar (with `v1.0.0` release).
- **Last verified:** Compiled cleanly with Swift 6.2.3 (`-swift-version 5`), ad-hoc signed, launched, and verified reading live HID heartbeats from the connected receiver. Also confirmed `payload[9]` reports Channel Mode (`0x00` = Mono, `0x01` = Stereo).

## Completed Work
- `src/LarkA1HID.swift` — IOKit HID transport (`IOHIDManager` / `IOHIDDeviceSetReport` / `IOHIDDeviceGetReport`) implementing Lark A1 V2 64-byte feature reports (Report ID `0x05`).
- `src/main.swift` — AppKit `NSStatusBar` menu bar app with 5-second background polling, color-coded low-battery warning (red ≤ 10%, orange ≤ 20%), interactive transmitter mute toggles, noise cancellation / gain / tone / reverb / LED controls, and `LaunchAgents` login-item toggle.
- `build.sh` — Single-command build, bundle, ad-hoc sign, and `--install` script targeting `/Applications/LarkA1Bar.app`.

## Key Decisions & Constraints
- **Zero external dependencies:** Pure Swift + AppKit + IOKit so it compiles natively with `swiftc` and runs with minimal memory.
- **Open/close per poll:** Opens and closes the HID handle on a serial background queue every 5s so unplugging/replugging the USB receiver recovers automatically without stale handles.
- **Launch at Login:** Uses `~/Library/LaunchAgents/com.bahador.larka1bar.plist` rather than `SMAppService` to avoid requiring Developer ID signing/notarization.
- **Protocol source:** Hollyland Lark A1 V2 HID feature report layout (`05 03 AA|BB DD cmd lenHi lenLo payload EF`), cross-checked against live hardware responses.

## Next Roadmap Steps
- Optional: Add macOS low-battery notification banner (once per TX when dropping ≤ 10%).
- Optional: Add custom app icon (`.icns`) for Finder / Spotlight.
- Optional: Add a CLI flag (`--json` or `--once`) to the binary if terminal queries are ever needed.

## Resume Instructions
1. Edit source files in `src/`.
2. Rebuild and reinstall: `./build.sh --install && open /Applications/LarkA1Bar.app`.
