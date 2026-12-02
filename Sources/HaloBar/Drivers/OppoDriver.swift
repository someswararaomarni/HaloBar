import Foundation

/// Realme Buds, OnePlus Buds and OPPO Enco (the "HeyMelody / Realme Link" protocol family).
///
/// Frame: AA | LEB128 length (7 + payload) | 00 00 | command (LE16) | seq | payload length (LE16) | payload
/// Responses come back with command | 0x8000. Requests are sent one at a time.
final class OppoDriver: BudsDriver {
    enum Brand { case realme, oneplus, oppo }

    enum Cmd: UInt16 {
        case firmwareReq = 0x0105
        case batteryReq = 0x0106
        case touchConfigReq = 0x0108
        case earbudsStatusReq = 0x0109
        case multipointDevicesReq = 0x0112
        case ancConfigReq = 0x010C
        case miscConfigReq = 0x010D
        case subscriptionPush = 0x0204
        case subscriptionSet = 0x0205
        case findDevice = 0x0400
        case touchConfigSet = 0x0401
        case miscConfigSet = 0x0403
        case ancConfigSet = 0x0404
        case findPhone = 0x0502
    }

    enum AncValue: UInt8 {
        case off = 0x01, transparency = 0x02, low = 0x04, high = 0x08, normal = 0x10, dynamic = 0x20
    }

    enum Misc: UInt8 { case gameMode = 0x06, multipoint = 0x11, hiRes = 0x18 }

    let brand: Brand
    let name: String
    let state = BudsState()
    weak var transport: BudsTransport?

    private var buffer: [UInt8] = []
    private var seq: UInt8 = 0
    private var queue: [(cmd: UInt16, payload: [UInt8])] = []
    private var inFlight: UInt16?
    private var timeout: Timer?
    private var handshakeDone = false
    private var pollTimer: Timer?

    init(name: String) {
        self.name = name
        let n = name.lowercased()
        brand = n.contains("realme") ? .realme : n.contains("oneplus") ? .oneplus : .oppo
    }

    static func matches(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("realme") || n.contains("oneplus") || n.contains("oppo") || n.contains("enco")
    }

    var family: BudsFamily { .oppo }
    /// Realme Buds Air 8 exposes its control protocol on a service named "Realme Haydn";
    /// other models in this family use HeyMelody-branded names.
    var preferredServiceNames: [String] { ["Haydn", "Melody"] }
    var modelName: String { name }

    var serviceUUIDs: [[UInt8]] {
        let vendor = UUIDBytes.from("0000079a-d102-11e1-9b23-00025b00a5a5")
        // Newer Realme models (Air6 and later) use plain Serial Port; older ones the vendor UUID.
        return [UUIDBytes.serialPort, vendor]
    }

    /// Built from what the buds report when asked, so cheaper models (no ANC, no multipoint, fewer gestures)
    /// only show what they actually have. Nothing is shown for a feature until the buds confirm it.
    var capabilities: Capabilities {
        let r = state.reportedFeatures
        var c = Capabilities()
        if r.contains(.anc) {
            c.noiseModes = [.off, .anc, .ambient]
            if r.contains(.ancLevels) {
                c.noiseModes.append(.adaptive)
                c.ancLevels = [
                    Choice(id: Int(AncValue.low.rawValue), title: "Mild"),
                    Choice(id: Int(AncValue.normal.rawValue), title: "Moderate"),
                    Choice(id: Int(AncValue.high.rawValue), title: "Max"),
                ]
            }
        }
        c.gestures = Gesture.allCases.filter { r.contains(.gesture($0)) }
        c.gestureActions = [
            Choice(id: 0x00, title: "None"),
            Choice(id: 0x01, title: "Play / Pause"),
            Choice(id: brand == .realme ? 0x04 : 0x03, title: "Voice assistant"),
            Choice(id: 0x05, title: "Previous track"),
            Choice(id: 0x06, title: "Next track"),
            Choice(id: 0x0B, title: "Volume up"),
            Choice(id: 0x0C, title: "Volume down"),
        ]
        if r.contains(.anc) { c.gestureActions.append(Choice(id: 0x08, title: "Noise control")) }
        if r.contains(.gameMode) { c.gestureActions.append(Choice(id: 0x11, title: "Game mode")) }
        c.findBuds = true
        c.gameMode = r.contains(.gameMode)
        c.hiResAudio = r.contains(.hiRes)
        c.multipoint = r.contains(.multipoint)
        c.linkedDevices = r.contains(.linkedDevices)
        return c
    }

    // MARK: Framing

    static func encode(cmd: UInt16, seq: UInt8, payload: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [0xAA]
        var len = 7 + payload.count
        repeat {
            var b = UInt8(len & 0x7F)
            len >>= 7
            if len > 0 { b |= 0x80 }
            out.append(b)
        } while len > 0
        out += [0x00, 0x00, UInt8(cmd & 0xFF), UInt8(cmd >> 8), seq,
                UInt8(payload.count & 0xFF), UInt8(payload.count >> 8)]
        out += payload
        return out
    }

    static func decode(_ buffer: inout [UInt8]) -> [(cmd: UInt16, payload: [UInt8])] {
        var out: [(UInt16, [UInt8])] = []
        while true {
            guard let start = buffer.firstIndex(of: 0xAA) else { buffer.removeAll(); break }
            if start > 0 { buffer.removeFirst(start) }
            var idx = 1, len = 0, shift = 0, complete = false
            while idx < buffer.count, idx < 4 {
                let b = buffer[idx]
                len |= Int(b & 0x7F) << shift
                shift += 7
                idx += 1
                if b & 0x80 == 0 { complete = true; break }
            }
            guard complete else {
                if buffer.count >= 4 { buffer.removeFirst() ; continue }
                break
            }
            guard len >= 7, len < 4096 else { buffer.removeFirst(); continue }
            // The two bytes after the length are a small flags field (0, 4 or 8 seen); anything else is noise.
            if buffer.count >= idx + 2, buffer[idx + 1] != 0 || buffer[idx] > 0x10 { buffer.removeFirst(); continue }
            guard buffer.count >= idx + len else { break }
            let body = Array(buffer[idx..<(idx + len)])
            buffer.removeFirst(idx + len)
            let cmd = UInt16(body[2]) | UInt16(body[3]) << 8
            let plen = Int(body[5]) | Int(body[6]) << 8
            let payload = Array(body[7..<min(body.count, 7 + plen)])
            out.append((cmd, payload))
        }
        return out
    }

    // MARK: Queue

    private func enqueue(_ cmd: Cmd, _ payload: [UInt8] = []) {
        queue.append((cmd.rawValue, payload))
        pump()
    }

    private func pump() {
        guard inFlight == nil, !queue.isEmpty else { return }
        let next = queue.removeFirst()
        inFlight = next.cmd
        let name = Cmd(rawValue: next.cmd).map { "\($0)" } ?? String(format: "0x%04X", next.cmd)
        transport?.log("→ \(name) \(next.payload.hex)")
        transport?.write(Self.encode(cmd: next.cmd, seq: seq, payload: next.payload))
        seq &+= 1
        timeout?.invalidate()
        timeout = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.transport?.log("· no reply to \(name)")
            self.inFlight = nil
            self.pump()
        }
    }

    // MARK: Lifecycle

    func start() {
        seq = 0
        enqueue(.batteryReq)
        enqueue(.miscConfigReq, [3, Misc.gameMode.rawValue, Misc.multipoint.rawValue, Misc.hiRes.rawValue])
        enqueue(.ancConfigReq, [0x01, 0x01])
        enqueue(.ancConfigReq, [0x04, 0x01])
        enqueue(.earbudsStatusReq)
        enqueue(.multipointDevicesReq)
        enqueue(.touchConfigReq, [0x02, 0x03, 0x01])
        // Ask to be told about battery, wear status, ANC, game mode and multipoint changes.
        enqueue(.subscriptionSet, [0x09, 0x01, 0x02, 0x03, 0x05, 0x06])
        enqueue(.firmwareReq)
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.enqueue(.batteryReq)
        }
    }

    func refresh() {
        guard queue.isEmpty, inFlight == nil else { return }
        enqueue(.batteryReq)
        enqueue(.ancConfigReq, [0x01, 0x01])
        enqueue(.multipointDevicesReq)
    }

    func stop() {
        pollTimer?.invalidate()
        timeout?.invalidate()
        queue.removeAll()
        inFlight = nil
    }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (cmd, payload) in Self.decode(&buffer) {
            if !handshakeDone { handshakeDone = true; transport?.handshakeSucceeded() }
            handle(cmd, payload)
            if let f = inFlight, cmd == f | 0x8000 {
                timeout?.invalidate()
                inFlight = nil
                pump()
            }
        }
    }

    func handle(_ cmd: UInt16, _ p: [UInt8]) {
        transport?.log(String(format: "← 0x%04X ", cmd) + p.hex)
        switch cmd {
        case Cmd.batteryReq.rawValue | 0x8000 where p.first == 0:
            parseBattery(p)
        case Cmd.ancConfigReq.rawValue | 0x8000 where p.count >= 3 && p[0] == 0:
            if p[1] == 0x01 { state.reportedFeatures.insert(.anc) }
            if p[1] == 0x04 { state.reportedFeatures.insert(.ancLevels) }
            parseAnc(type: p[1], value: p[p.count - 1])
        case Cmd.miscConfigReq.rawValue | 0x8000 where p.count >= 2 && p[0] == 0:
            var i = 2
            while i + 1 < p.count {
                switch Misc(rawValue: p[i]) {
                case .gameMode: state.reportedFeatures.insert(.gameMode)
                case .multipoint: state.reportedFeatures.insert(.multipoint)
                case .hiRes: state.reportedFeatures.insert(.hiRes)
                case nil: break
                }
                applyMisc(type: p[i], on: p[i + 1] == 1)
                i += 2
            }
        case Cmd.touchConfigReq.rawValue | 0x8000 where p.count >= 2 && p[0] == 0:
            var i = 2
            while i + 3 < p.count {
                let side: Side? = p[i] == 1 ? .left : p[i] == 2 ? .right : nil
                let type = Int(p[i + 1]) | Int(p[i + 2]) << 8
                if let side, let g = Gesture(rawValue: type) {
                    state.reportedFeatures.insert(.gesture(g))
                    state.gestureActions[GestureKey(side: side, gesture: g)] = Int(p[i + 3])
                }
                i += 4
            }
        case Cmd.earbudsStatusReq.rawValue | 0x8000 where p.first == 0:
            state.reportedFeatures.insert(.wearStatus)
            parseWear(p)
        case Cmd.multipointDevicesReq.rawValue | 0x8000 where p.first == 0:
            state.linkedDevices = Self.parseLinkedDevices(p)
            if !state.linkedDevices.isEmpty { state.reportedFeatures.insert(.linkedDevices) }
        case Cmd.firmwareReq.rawValue | 0x8000 where p.count > 1:
            parseFirmware(Array(p.dropFirst()))
        case Cmd.subscriptionPush.rawValue where !p.isEmpty:
            switch p[0] {
            case 0x01: parseBattery(p)
            case 0x02: parseWear(p)
            case 0x03 where p.count >= 3: parseAnc(type: p[1], value: p[p.count - 1])
            case 0x05 where p.count >= 2: state.gameMode = p[1] == 1
            default: break
            }
        default:
            break
        }
    }

    private func parseBattery(_ p: [UInt8]) {
        guard p.count >= 2 else { return }
        var i = 2
        while i + 1 < p.count {
            let level = Int(p[i + 1] & 0x7F)
            let charging = p[i + 1] & 0x80 != 0
            switch p[i] {
            case 1: state.batteryLeft = level; state.chargingLeft = charging
            case 2: state.batteryRight = level; state.chargingRight = charging
            case 3 where level > 0: state.batteryCase = level; state.chargingCase = charging
            default: break
            }
            i += 2
        }
    }

    /// [0x00, count, entries...]; each entry: MAC (6 bytes, reversed), kind, connected (2 = yes),
    /// active (1 = playing), name length, UTF-8 name (NUL-terminated). Layout read from a Realme Buds Air8.
    static func parseLinkedDevices(_ p: [UInt8]) -> [LinkedDevice] {
        guard p.count >= 2 else { return [] }
        var out: [LinkedDevice] = []
        var i = 2
        for _ in 0..<Int(p[1]) {
            guard i + 10 <= p.count else { break }
            let mac = p[i..<(i + 6)].reversed().map { String(format: "%02X", $0) }.joined(separator: ":")
            let connected = p[i + 7] == 0x02
            let active = p[i + 8] == 0x01
            let len = Int(p[i + 9])
            guard i + 10 + len <= p.count else { break }
            let nameBytes = p[(i + 10)..<(i + 10 + len)].prefix { $0 != 0 }
            let name = String(decoding: nameBytes, as: UTF8.self)
            out.append(LinkedDevice(address: mac, name: name.isEmpty ? mac : name, connected: connected, active: active))
            i += 10 + len
        }
        return out
    }

    /// [status/type, count, (index, value)...]: index 1 = left, 2 = right; value 0 in case, 1 out of ear, 3 in ear.
    private func parseWear(_ p: [UInt8]) {
        var i = 2
        while i + 1 < p.count {
            let w: WearState = switch p[i + 1] { case 0: .inCase; case 1: .outOfEar; case 3: .wearing; default: .unknown }
            if p[i] == 1 { state.wearLeft = w } else if p[i] == 2 { state.wearRight = w }
            i += 2
        }
    }

    private func parseAnc(type: UInt8, value: UInt8) {
        guard type == 0x01, let v = AncValue(rawValue: value) else { return }
        switch v {
        case .off: state.noiseMode = .off
        case .transparency: state.noiseMode = .ambient
        case .dynamic: state.noiseMode = .adaptive
        case .low, .normal, .high:
            state.noiseMode = .anc
            state.ancLevel = Int(v.rawValue)
        }
    }

    private func applyMisc(type: UInt8, on: Bool) {
        switch Misc(rawValue: type) {
        case .gameMode: state.gameMode = on
        case .multipoint: state.multipoint = on
        case .hiRes: state.hiResAudio = on
        case nil: break
        }
    }

    private func parseFirmware(_ bytes: [UInt8]) {
        guard let text = String(bytes: bytes, encoding: .ascii) else { return }
        let parts = text.split(separator: ",").map(String.init)
        var versions: [String] = []
        var i = 0
        while i + 2 < parts.count {
            if parts[i + 1] == "2", parts[i + 2].contains("."), !versions.contains(parts[i + 2]) { versions.append(parts[i + 2]) }
            i += 3
        }
        state.firmware = versions.isEmpty ? text.trimmingCharacters(in: .controlCharacters) : versions.joined(separator: " / ")
    }

    // MARK: Commands

    func setNoiseMode(_ mode: NoiseMode) {
        state.noiseMode = mode
        let v: UInt8 = switch mode {
        case .off: AncValue.off.rawValue
        case .ambient: AncValue.transparency.rawValue
        case .adaptive: AncValue.dynamic.rawValue
        case .anc: UInt8(state.ancLevel ?? Int(AncValue.high.rawValue))
        }
        enqueue(.ancConfigSet, [0x01, 0x01, v])
    }

    func setAncLevel(_ level: Int) {
        state.ancLevel = level
        state.noiseMode = .anc
        enqueue(.ancConfigSet, [0x01, 0x01, UInt8(level)])
    }

    func setGesture(_ key: GestureKey, action: Int) {
        state.gestureActions[key] = action
        let side: UInt8 = key.side == .left ? 0x01 : 0x02
        let t = key.gesture.rawValue
        enqueue(.touchConfigSet, [0x01, side, UInt8(t & 0xFF), UInt8(t >> 8), UInt8(action)])
    }

    func setFindBuds(_ on: Bool) {
        state.findingBuds = on
        enqueue(.findDevice, [on ? 0x01 : 0x00])
    }

    func setToggle(_ toggle: BudsToggle, _ on: Bool) {
        let misc: Misc
        switch toggle {
        case .gameMode: state.gameMode = on; misc = .gameMode
        case .hiResAudio: state.hiResAudio = on; misc = .hiRes
        case .multipoint: state.multipoint = on; misc = .multipoint
        default: return
        }
        enqueue(.miscConfigSet, [misc.rawValue, on ? 0x01 : 0x00])
    }
}
