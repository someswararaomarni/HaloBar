import Foundation

/// JBL headphones and earbuds built on Airoha chips (e.g. Tune 770NC, AB156x), read over the chip's
/// "Airoha_APP" RFCOMM service using Airoha's RACE protocol.
///
/// Frame: 05 | type (5A request, 5B response, 5C/5D notification) | length (LE16 = id + payload) | id (LE16) | payload
/// Battery (0x0CD6) answers with an ack and then a notification [status, role, percent].
/// Noise control (as documented by the JBL-Headphones-Linux project for the Tune 770NC):
///   read  0x0901 [05 00]  → reply / push [05 00 status mode]   mode 00 off, 01 ANC, 0A ambient aware
///   set   0x0E06 [00 0B] off · [00 0A 01] ANC · [00 0A 0A] ambient aware
/// Shown only after the headset answers the read, so models without it don't get dead buttons.
final class JBLDriver: BudsDriver {
    let name: String
    let state = BudsState()
    weak var transport: BudsTransport?
    private var buffer: [UInt8] = []
    private var handshakeDone = false
    private var pollTimer: Timer?

    init(name: String) { self.name = name }

    static func matches(_ name: String) -> Bool { name.lowercased().hasPrefix("jbl") }

    var family: BudsFamily { .jbl }
    var modelName: String { name }
    var serviceUUIDs: [[UInt8]] { [] }
    var preferredServiceNames: [String] { ["Airoha_APP"] }
    var capabilities: Capabilities {
        var c = Capabilities()
        let r = state.reportedFeatures
        if r.contains(.anc) { c.noiseModes = [.off, .anc, .ambient] }
        if r.contains(.equalizer) {
            c.eqPresets = [Choice(id: 0, title: "Off"), Choice(id: 1, title: "Built-in"), Choice(id: 3, title: "My EQ (JBL app)")]
        }
        c.gameMode = r.contains(.gameMode)
        c.sidetone = r.contains(.sidetone)
        c.volumeLimit = r.contains(.volumeLimit)
        c.autoPowerOff = r.contains(.autoPowerOff)
        return c
    }

    static func frame(_ id: UInt16, _ payload: [UInt8]) -> [UInt8] {
        let len = 2 + payload.count
        return [0x05, 0x5A, UInt8(len & 0xFF), UInt8(len >> 8), UInt8(id & 0xFF), UInt8(id >> 8)] + payload
    }

    static func decode(_ buffer: inout [UInt8]) -> [(type: UInt8, id: UInt16, payload: [UInt8])] {
        var out: [(UInt8, UInt16, [UInt8])] = []
        while buffer.count >= 6 {
            guard let start = buffer.firstIndex(of: 0x05) else { buffer.removeAll(); break }
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 6 else { break }
            let len = Int(buffer[2]) | Int(buffer[3]) << 8
            guard (0x5A...0x5D).contains(buffer[1]), len >= 2, len < 2048 else { buffer.removeFirst(); continue }
            guard buffer.count >= 4 + len else { break }
            let id = UInt16(buffer[4]) | UInt16(buffer[5]) << 8
            out.append((buffer[1], id, Array(buffer[6..<(4 + len)])))
            buffer.removeFirst(4 + len)
        }
        return out
    }

    /// Diagnostics: send an arbitrary read query over the live connection.
    func sendQuery(_ id: UInt16, _ payload: [UInt8]) { send(id, payload) }

    private func send(_ id: UInt16, _ payload: [UInt8] = []) {
        transport?.log(String(format: "→ %04X ", id) + payload.hex)
        transport?.write(Self.frame(id, payload))
    }

    func start() {
        send(0x0CD6, [0x00])   // battery
        send(0x1E08)           // chip / firmware build
        send(0x0901, [0x05, 0x00])   // noise mode
        send(0x0901, [0x00, 0x00])   // EQ slot
        send(0x1101, [0xA9, 0x00])   // Smart Audio & Video
        send(0x2C83, [0x07, 0x00])   // VoiceAware
        send(0x2C83, [0x01, 0x00])   // auto power off
        send(0x0014)                 // volume limiter
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.send(0x0CD6, [0x00]) }
    }

    func stop() { pollTimer?.invalidate() }
    func refresh() { send(0x0CD6, [0x00]) }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (type, id, payload) in Self.decode(&buffer) {
            if !handshakeDone { handshakeDone = true; transport?.handshakeSucceeded() }
            handle(type, id, payload)
        }
    }

    func handle(_ type: UInt8, _ id: UInt16, _ p: [UInt8]) {
        transport?.log(String(format: "← %02X %04X ", type, id) + p.hex)
        switch id {
        case 0x0CD6 where type == 0x5D && p.count >= 3 && p[0] == 0x00:
            state.batteryLeft = Int(min(p[2], 100))
        case 0x0901 where p.count >= 4 && p[0] == 0x05 && p[1] == 0x00 && p[2] == 0x00:
            state.reportedFeatures.insert(.anc)
            switch p[3] {
            case 0x00: state.noiseMode = .off
            case 0x01...0x04: state.noiseMode = .anc
            case 0x0A: state.noiseMode = .ambient
            default: state.noiseMode = nil   // e.g. TalkThru, which HaloBar doesn't offer
            }
        case 0x0901 where p.count >= 4 && p[0] == 0x00 && p[1] == 0x00 && p[2] == 0x00:
            state.reportedFeatures.insert(.equalizer)
            state.eqPreset = Int(p[3])
        case 0x1101 where type == 0x5B && p.count >= 7 && p[0] == 0x00:
            // [status, ?, ?, AAC LE16, SBC LE16, …]: 256 = audio profile, 197 = video (low latency).
            state.reportedFeatures.insert(.gameMode)
            state.gameMode = (Int(p[3]) | Int(p[4]) << 8) == 197
        case 0x2C83 where p.count >= 4 && p[0] == 0x00:
            switch p[1] {
            case 0x07: state.reportedFeatures.insert(.sidetone); state.sidetone = p[3] == 0x01
            case 0x01: state.reportedFeatures.insert(.autoPowerOff); state.autoPowerOff = p[3] == 0x01
            default: break
            }
        case 0x0014 where type == 0x5B && p.count >= 2 && p[0] == 0x00:
            state.reportedFeatures.insert(.volumeLimit)
            state.volumeLimit = p[1] == 0x01
        case 0x1E08 where p.count > 1:
            // [status] then NUL-padded chip name, SDK name and build date.
            let fields = p.dropFirst().split(separator: 0).map { String(decoding: $0, as: UTF8.self) }.filter { !$0.isEmpty }
            if let chip = fields.first { state.firmware = fields.count > 2 ? "\(chip) · \(fields[2])" : chip }
        default:
            break
        }
    }

    func setNoiseMode(_ mode: NoiseMode) {
        let payload: [UInt8]
        switch mode {
        case .off: payload = [0x00, 0x0B]
        case .anc: payload = [0x00, 0x0A, 0x01]
        case .ambient: payload = [0x00, 0x0A, 0x0A]
        case .adaptive: return
        }
        state.noiseMode = mode
        send(0x0E06, payload)
        // The write is confirmed by reading the mode back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.send(0x0901, [0x05, 0x00]) }
    }
    func setEqualizer(_ preset: Int) {
        state.eqPreset = preset
        send(0x0900, [0x00, 0x00, UInt8(preset)])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.send(0x0901, [0x00, 0x00]) }
    }

    func setToggle(_ toggle: BudsToggle, _ on: Bool) {
        switch toggle {
        case .gameMode:
            state.gameMode = on
            // Smart Audio & Video profiles: [a8 00, AAC LE16, SBC LE16, latency LE32, latency LE32].
            send(0x1101, on ? [0xA8, 0x00, 0xC5, 0x00, 0x2E, 0x00, 0x64, 0x00, 0x00, 0x00, 0xFA, 0x00, 0x00, 0x00]
                            : [0xA8, 0x00, 0x00, 0x01, 0x35, 0x00, 0x96, 0x00, 0x00, 0x00, 0xFA, 0x00, 0x00, 0x00])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.send(0x1101, [0xA9, 0x00]) }
        case .sidetone:
            state.sidetone = on
            send(0x2C82, [0x07, 0x00, on ? 0x01 : 0x00])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.send(0x2C83, [0x07, 0x00]) }
        case .volumeLimit:
            state.volumeLimit = on
            send(0x0015, [on ? 0x01 : 0x00])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.send(0x0014) }
        case .autoPowerOff:
            state.autoPowerOff = on
            send(0x2C82, [0x01, 0x00, on ? 0x01 : 0x00, 0x00, 0x08, 0x07])   // 30 minutes (1800 s)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.send(0x2C83, [0x01, 0x00]) }
        default:
            break
        }
    }

    func setGesture(_ key: GestureKey, action: Int) {}
    func setFindBuds(_ on: Bool) {}
}
