import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let client = LarkA1Client()
    private let hidQueue = DispatchQueue(label: "com.bahador.larka1bar.hid", qos: .utility)
    private var pollTimer: Timer?
    private var latestHeartbeat: LarkHeartbeat?
    private var isConnected = false
    private var lastError: String?

    private let launchAgentLabel = "com.bahador.larka1bar"
    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(launchAgentLabel).plist")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let autosaveName = "LarkA1Battery"
        UserDefaults.standard.register(defaults: [
            "NSStatusItem Preferred Position \(autosaveName)": 360.0
        ])
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = autosaveName
        menu.delegate = self
        statusItem.menu = menu

        updateStatusButton()
        rebuildMenu()
        pollNow()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.pollNow()
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        rebuildMenu()
        pollNow()
    }

    private func pollNow() {
        hidQueue.async { [weak self] in
            guard let self else { return }
            do {
                let hb = try self.client.readHeartbeat()
                DispatchQueue.main.async {
                    self.isConnected = true
                    self.latestHeartbeat = hb
                    self.lastError = nil
                    self.updateStatusButton()
                    self.rebuildMenu()
                }
            } catch LarkError.notConnected {
                DispatchQueue.main.async {
                    self.isConnected = false
                    self.latestHeartbeat = nil
                    self.lastError = nil
                    self.updateStatusButton()
                    self.rebuildMenu()
                }
            } catch {
                DispatchQueue.main.async {
                    self.isConnected = false
                    self.latestHeartbeat = nil
                    self.lastError = error.localizedDescription
                    self.updateStatusButton()
                    self.rebuildMenu()
                }
            }
        }
    }

    private func runCommand(_ action: @escaping () throws -> LarkHeartbeat) {
        hidQueue.async { [weak self] in
            guard let self else { return }
            do {
                let hb = try action()
                DispatchQueue.main.async {
                    self.isConnected = true
                    self.latestHeartbeat = hb
                    self.lastError = nil
                    self.updateStatusButton()
                    self.rebuildMenu()
                }
            } catch {
                DispatchQueue.main.async {
                    self.lastError = error.localizedDescription
                    self.rebuildMenu()
                }
            }
        }
    }

    private func updateStatusButton() {
        guard let button = statusItem.button else { return }

        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

        guard isConnected, let hb = latestHeartbeat else {
            let img = NSImage(systemSymbolName: "mic.slash", accessibilityDescription: "Lark A1 Disconnected")
            img?.isTemplate = true
            button.image = img
            button.imagePosition = .imageOnly
            button.title = ""
            button.attributedTitle = NSAttributedString(string: "")
            button.toolTip = lastError ?? "Hollyland Lark A1 not connected"
            return
        }

        let onlineTxs = hb.transmitters.filter { $0.online }
        let allMuted = !onlineTxs.isEmpty && onlineTxs.allSatisfy { $0.muted }
        let hasLowBattery = onlineTxs.contains { $0.batteryPercent <= 10 }

        let symbolName = allMuted ? "mic.slash.fill" : "mic.fill"
        let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Hollyland Lark A1")
        img?.isTemplate = true
        button.image = img
        button.imagePosition = .imageLeading

        if onlineTxs.isEmpty {
            button.attributedTitle = NSAttributedString(
                string: " —",
                attributes: [.font: font]
            )
            button.toolTip = "Lark A1 receiver connected (no transmitters online)"
            return
        }

        let title = NSMutableAttributedString(string: " ")
        for (idx, tx) in onlineTxs.enumerated() {
            if idx > 0 {
                title.append(NSAttributedString(string: " · ", attributes: [.font: font]))
            }
            let prefix = onlineTxs.count == 1 ? "TX\(tx.index) " : ""
            let mutedSuffix = tx.muted ? " ✕" : ""
            var attrs: [NSAttributedString.Key: Any] = [.font: font]
            if tx.batteryPercent <= 10 {
                attrs[.foregroundColor] = NSColor.systemRed
            } else if tx.batteryPercent <= 20 {
                attrs[.foregroundColor] = NSColor.systemOrange
            }
            title.append(NSAttributedString(string: "\(prefix)\(tx.batteryPercent)%\(mutedSuffix)", attributes: attrs))
        }

        button.attributedTitle = title
        let summary = onlineTxs.map { "TX \($0.index): \($0.batteryPercent)%" + ($0.muted ? " (Muted)" : "") }.joined(separator: "  |  ")
        button.toolTip = hasLowBattery ? "⚠️ Low battery — \(summary)" : summary
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        if !isConnected || latestHeartbeat == nil {
            let header = NSMenuItem(title: "Hollyland Lark A1 — Not Connected", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            if let err = lastError {
                let errItem = NSMenuItem(title: err, action: nil, keyEquivalent: "")
                errItem.isEnabled = false
                menu.addItem(errItem)
            }
        } else if let hb = latestHeartbeat {
            let header = NSMenuItem(title: "Hollyland Lark A1", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            for tx in hb.transmitters {
                let title: String
                if tx.online {
                    let icon: String
                    if tx.batteryPercent <= 10 {
                        icon = "🔴"
                    } else if tx.batteryPercent <= 25 {
                        icon = "🟠"
                    } else {
                        icon = "🟢"
                    }
                    let muteLabel = tx.muted ? "  [Muted]" : ""
                    let lowLabel = tx.batteryPercent <= 10 ? "  (Low)" : ""
                    title = "\(icon) TX \(tx.index):  \(tx.batteryPercent)%\(muteLabel)\(lowLabel)"
                } else {
                    title = "⚪ TX \(tx.index):  Offline"
                }

                let item = NSMenuItem(title: title, action: tx.online ? #selector(toggleMute(_:)) : nil, keyEquivalent: "")
                item.target = self
                item.tag = tx.index
                item.toolTip = tx.online ? "Click to toggle mute for TX \(tx.index)" : "Transmitter offline"
                menu.addItem(item)
            }

            menu.addItem(.separator())

            // Noise Cancellation
            let noiseItem = NSMenuItem(title: "Noise Cancellation: \(noiseLabel(on: hb.noiseOn, level: hb.noiseLevel))", action: nil, keyEquivalent: "")
            let noiseMenu = NSMenu()
            let noiseOptions: [(String, Int)] = [("Off", -1), ("Weak", 0), ("Medium", 1), ("Strong", 2)]
            for (label, tag) in noiseOptions {
                let opt = NSMenuItem(title: label, action: #selector(selectNoise(_:)), keyEquivalent: "")
                opt.target = self
                opt.tag = tag
                if (!hb.noiseOn && tag == -1) || (hb.noiseOn && hb.noiseLevel == tag) {
                    opt.state = .on
                }
                noiseMenu.addItem(opt)
            }
            noiseItem.submenu = noiseMenu
            menu.addItem(noiseItem)

            // Gain
            let gainItem = NSMenuItem(title: "Gain: \(hb.gain + 1) / 6", action: nil, keyEquivalent: "")
            let gainMenu = NSMenu()
            for step in 0..<6 {
                let opt = NSMenuItem(title: "Level \(step + 1)", action: #selector(selectGain(_:)), keyEquivalent: "")
                opt.target = self
                opt.tag = step
                if hb.gain == step { opt.state = .on }
                gainMenu.addItem(opt)
            }
            gainItem.submenu = gainMenu
            menu.addItem(gainItem)

            // Tone
            let toneItem = NSMenuItem(title: "Tone: \(toneLabel(hb.tone))", action: nil, keyEquivalent: "")
            let toneMenu = NSMenu()
            for (label, tag) in [("Overcast", 1), ("Bright", 2), ("Balance", 3)] {
                let opt = NSMenuItem(title: label, action: #selector(selectTone(_:)), keyEquivalent: "")
                opt.target = self
                opt.tag = tag
                if hb.tone == tag { opt.state = .on }
                toneMenu.addItem(opt)
            }
            toneItem.submenu = toneMenu
            menu.addItem(toneItem)

            // Reverb
            let reverbItem = NSMenuItem(title: "Reverb: \(hb.reverbOn ? "Level \(hb.reverbLevel + 1)" : "Off")", action: nil, keyEquivalent: "")
            let reverbMenu = NSMenu()
            for (label, tag) in [("Off", -1), ("Level 1", 0), ("Level 2", 1), ("Level 3", 2)] {
                let opt = NSMenuItem(title: label, action: #selector(selectReverb(_:)), keyEquivalent: "")
                opt.target = self
                opt.tag = tag
                if (!hb.reverbOn && tag == -1) || (hb.reverbOn && hb.reverbLevel == tag) {
                    opt.state = .on
                }
                reverbMenu.addItem(opt)
            }
            reverbItem.submenu = reverbMenu
            menu.addItem(reverbItem)

            // Status Light
            let lightItem = NSMenuItem(title: "Transmitter LEDs", action: #selector(toggleLight), keyEquivalent: "")
            lightItem.target = self
            lightItem.state = hb.lightOn ? .on : .off
            menu.addItem(lightItem)
        }

        menu.addItem(.separator())

        let refreshItem = NSMenuItem(title: "Refresh Now", action: #selector(refreshClicked), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = isLaunchAtLoginEnabled() ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit LarkA1Bar", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func noiseLabel(on: Bool, level: Int) -> String {
        guard on else { return "Off" }
        switch level {
        case 0: return "Weak"
        case 1: return "Medium"
        case 2: return "Strong"
        default: return "On"
        }
    }

    private func toneLabel(_ tone: Int) -> String {
        switch tone {
        case 1: return "Overcast"
        case 2: return "Bright"
        case 3: return "Balance"
        default: return "Default"
        }
    }

    @objc private func toggleMute(_ sender: NSMenuItem) {
        guard let hb = latestHeartbeat,
              let tx = hb.transmitters.first(where: { $0.index == sender.tag }) else { return }
        runCommand { [client] in try client.setMute(txIndex: tx.index, muted: !tx.muted) }
    }

    @objc private func selectNoise(_ sender: NSMenuItem) {
        let on = sender.tag >= 0
        let level = on ? sender.tag : (latestHeartbeat?.noiseLevel ?? 0)
        runCommand { [client] in try client.setNoise(on: on, level: level) }
    }

    @objc private func selectGain(_ sender: NSMenuItem) {
        runCommand { [client] in try client.setGain(sender.tag) }
    }

    @objc private func selectTone(_ sender: NSMenuItem) {
        runCommand { [client] in try client.setTone(sender.tag) }
    }

    @objc private func selectReverb(_ sender: NSMenuItem) {
        let on = sender.tag >= 0
        let level = on ? sender.tag : (latestHeartbeat?.reverbLevel ?? 0)
        runCommand { [client] in try client.setReverb(on: on, level: level) }
    }

    @objc private func toggleLight() {
        let currentlyOn = latestHeartbeat?.lightOn ?? true
        runCommand { [client] in try client.setLight(on: !currentlyOn) }
    }

    @objc private func refreshClicked() {
        pollNow()
    }

    private func isLaunchAtLoginEnabled() -> Bool {
        FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    @objc private func toggleLaunchAtLogin() {
        let fm = FileManager.default
        if isLaunchAtLoginEnabled() {
            try? fm.removeItem(at: launchAgentURL)
        } else {
            let appExec = Bundle.main.executablePath ?? "/Applications/LarkA1Bar.app/Contents/MacOS/LarkA1Bar"
            let plist: [String: Any] = [
                "Label": launchAgentLabel,
                "ProgramArguments": [appExec],
                "RunAtLoad": true,
                "KeepAlive": false
            ]
            try? fm.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: launchAgentURL)
            }
        }
        rebuildMenu()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
