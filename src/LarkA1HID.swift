import Foundation
import IOKit.hid

struct TransmitterState: Sendable, Equatable {
    let index: Int          // 1-based (TX 1, TX 2, ...)
    let online: Bool
    let batteryPercent: Int
    let muted: Bool
}

struct LarkHeartbeat: Sendable, Equatable {
    let transmitters: [TransmitterState]
    let lightOn: Bool
    let noiseOn: Bool
    let noiseLevel: Int     // 0 = Weak, 1 = Medium, 2 = Strong
    let gain: Int           // 0...5 (displayed as 1...6)
    let tone: Int           // 1 = Overcast, 2 = Bright, 3 = Balance
    let reverbOn: Bool
    let reverbLevel: Int    // 0...2 (displayed as 1...3)
}

enum LarkError: Error, LocalizedError {
    case notConnected
    case hidError(String)
    case protocolError(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Lark A1 receiver not connected"
        case .hidError(let msg): return msg
        case .protocolError(let msg): return msg
        }
    }
}

final class LarkA1Client {
    static let vendorID = 0x3547
    static let productID = 0x0407
    static let reportID: CFIndex = 0x05
    static let reportLength = 64

    static let cmdHeart: UInt8 = 0x1F
    static let cmdSetGain: UInt8 = 0x03
    static let cmdSetReverb: UInt8 = 0x05
    static let cmdSetTone: UInt8 = 0x07
    static let cmdSetNoise: UInt8 = 0x13
    static let cmdSetMute: UInt8 = 0x16
    static let cmdSetLight: UInt8 = 0x21

    private func buildFrame(command: UInt8, payload: [UInt8] = []) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: Self.reportLength)
        report[0] = 0x05
        report[1] = 0x03
        report[2] = 0xAA
        report[3] = 0xDD
        report[4] = command
        if !payload.isEmpty {
            report[5] = UInt8((payload.count >> 8) & 0xFF)
            report[6] = UInt8(payload.count & 0xFF)
            for (i, b) in payload.enumerated() {
                report[7 + i] = b
            }
        }
        report[7 + payload.count] = 0xEF
        return report
    }

    private func parsePayload(reply: [UInt8], length: Int, expectedCommand: UInt8) throws -> [UInt8] {
        guard length >= 8 else {
            throw LarkError.protocolError("Reply too short (\(length) bytes)")
        }

        let offset: Int
        if reply[0] == 0x05 && reply[1] == 0x03 && reply[2] == 0xBB && reply[3] == 0xDD {
            offset = 0
        } else if reply[0] == 0x03 && reply[1] == 0xBB && reply[2] == 0xDD {
            offset = -1
        } else {
            throw LarkError.protocolError("Unexpected reply header")
        }

        let cmdIdx = 4 + offset
        let lenHiIdx = 5 + offset
        let lenLoIdx = 6 + offset
        let payloadStart = 7 + offset

        guard reply[cmdIdx] == expectedCommand else {
            throw LarkError.protocolError(String(format: "Unexpected command 0x%02X", reply[cmdIdx]))
        }

        let payloadLen = (Int(reply[lenHiIdx]) << 8) | Int(reply[lenLoIdx])
        guard payloadLen >= 0 && payloadStart + payloadLen <= length else {
            throw LarkError.protocolError("Invalid payload length \(payloadLen)")
        }

        return Array(reply[payloadStart..<(payloadStart + payloadLen)])
    }

    private func exchange(request: [UInt8], expectedCommand: UInt8) throws -> [UInt8] {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [
            kIOHIDVendorIDKey: Self.vendorID,
            kIOHIDProductIDKey: Self.productID
        ]
        IOHIDManagerSetDeviceMatching(mgr, match as CFDictionary)

        let openRet = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openRet == kIOReturnSuccess else {
            throw LarkError.hidError(String(format: "HID manager open failed (0x%X)", openRet))
        }
        defer {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        }

        guard let devSet = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>, !devSet.isEmpty else {
            throw LarkError.notConnected
        }

        var lastError: Error = LarkError.notConnected

        for dev in devSet {
            let devOpen = IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone))
            guard devOpen == kIOReturnSuccess else {
                lastError = LarkError.hidError(String(format: "Device open failed (0x%X)", devOpen))
                continue
            }
            defer {
                IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
            }

            let setRet = request.withUnsafeBufferPointer { ptr -> IOReturn in
                IOHIDDeviceSetReport(dev, kIOHIDReportTypeFeature, Self.reportID, ptr.baseAddress!, request.count)
            }
            guard setRet == kIOReturnSuccess else {
                lastError = LarkError.hidError(String(format: "SetReport failed (0x%X)", setRet))
                continue
            }

            usleep(35_000)

            var reply = [UInt8](repeating: 0, count: Self.reportLength)
            reply[0] = 0x05
            var replyLen: CFIndex = Self.reportLength
            let getRet = reply.withUnsafeMutableBufferPointer { ptr -> IOReturn in
                IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, Self.reportID, ptr.baseAddress!, &replyLen)
            }
            guard getRet == kIOReturnSuccess else {
                lastError = LarkError.hidError(String(format: "GetReport failed (0x%X)", getRet))
                continue
            }

            return try parsePayload(reply: reply, length: Int(replyLen), expectedCommand: expectedCommand)
        }

        throw lastError
    }

    func readHeartbeat() throws -> LarkHeartbeat {
        let req = buildFrame(command: Self.cmdHeart)
        let p = try exchange(request: req, expectedCommand: Self.cmdHeart)
        guard p.count >= 15 else {
            throw LarkError.protocolError("Heartbeat payload too short (\(p.count) bytes)")
        }

        var txs: [TransmitterState] = [
            TransmitterState(index: 1, online: p[0] == 1, batteryPercent: Int(p[2]), muted: p[4] == 1),
            TransmitterState(index: 2, online: p[1] == 1, batteryPercent: Int(p[3]), muted: p[5] == 1)
        ]

        if p.count >= 21 {
            txs.append(TransmitterState(index: 3, online: p[17] == 1, batteryPercent: Int(p[19]), muted: p.count > 21 && p[21] == 1))
            txs.append(TransmitterState(index: 4, online: p[18] == 1, batteryPercent: Int(p[20]), muted: p.count > 22 && p[22] == 1))
        }

        return LarkHeartbeat(
            transmitters: txs,
            lightOn: p[11] == 0,
            noiseOn: p[6] == 1,
            noiseLevel: Int(p[7]),
            gain: Int(p[8]),
            tone: Int(p[12]),
            reverbOn: p[13] == 1,
            reverbLevel: Int(p[14])
        )
    }

    func sendCommand(command: UInt8, payload: [UInt8]) throws -> LarkHeartbeat {
        let req = buildFrame(command: command, payload: payload)
        let ack = try exchange(request: req, expectedCommand: command)
        if ack.isEmpty || ack[0] != 0 {
            throw LarkError.protocolError("Receiver rejected command")
        }
        usleep(30_000)
        return try readHeartbeat()
    }

    func setMute(txIndex: Int, muted: Bool) throws -> LarkHeartbeat {
        try sendCommand(command: Self.cmdSetMute, payload: [UInt8(txIndex - 1), muted ? 1 : 0])
    }

    func setNoise(on: Bool, level: Int) throws -> LarkHeartbeat {
        try sendCommand(command: Self.cmdSetNoise, payload: [on ? 1 : 0, UInt8(level)])
    }

    func setGain(_ index: Int) throws -> LarkHeartbeat {
        try sendCommand(command: Self.cmdSetGain, payload: [UInt8(index)])
    }

    func setTone(_ tone: Int) throws -> LarkHeartbeat {
        try sendCommand(command: Self.cmdSetTone, payload: [UInt8(tone)])
    }

    func setReverb(on: Bool, level: Int) throws -> LarkHeartbeat {
        try sendCommand(command: Self.cmdSetReverb, payload: [on ? 1 : 0, UInt8(level)])
    }

    func setLight(on: Bool) throws -> LarkHeartbeat {
        try sendCommand(command: Self.cmdSetLight, payload: [on ? 0 : 1])
    }
}
