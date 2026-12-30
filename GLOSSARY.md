# GLOSSARY — LarkA1Bar

- **Lark A1 Receiver (RX):** Hollyland Lark A1 USB-C receiver (`VID 0x3547`, `PID 0x0407`) plugged into the Mac. Exposes both USB Audio Class and a vendor-specific USB HID control interface.
- **Transmitter (TX 1 / TX 2):** Individual wireless clip-on microphones paired with the receiver.
- **V2 HID Frame:** 64-byte USB HID Feature Report on Report ID `0x05` formatted as `05 03 AA|BB DD <cmd> <lenHi> <lenLo> <payload> EF` (`AA` = host request, `BB` = receiver reply).
- **Heartbeat (`0x1F`):** Status query command returning transmitter online flags, battery percentages, mute flags, noise reduction state/level, gain step (`0–5`), tone (`1–3`), reverb state/level, and LED state.
- **LaunchAgent:** User-level plist at `~/Library/LaunchAgents/com.bahador.larka1bar.plist` used to auto-start `LarkA1Bar.app` on macOS login.
