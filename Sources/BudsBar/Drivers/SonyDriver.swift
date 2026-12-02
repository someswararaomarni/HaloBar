import Foundation

/// Sony headphones and earbuds (WH-1000XM3–XM6, WF-1000XM3–XM5, WF-C500/C700N, LinkBuds).
/// Protocol as documented by Gadgetbridge's Sony implementation; V1 vs V2 is chosen from the init reply.
///
/// Frame: 3E | escaped( type | seq | length (BE32, payload only) | payload | checksum ) | 3C
/// Escape: 3C/3D/3E inside the body become 3D, (b & 0xEF). Checksum = sum of type…payload, mod 256.
final class SonyDriver: BudsDriver {
    enum Model: String, CaseIterable {
        case wh1000xm3 = "WH-1000XM3", wh1000xm4 = "WH-1000XM4", wh1000xm5 = "WH-1000XM5", wh1000xm6 = "WH-1000XM6"
        case wf1000xm3 = "WF-1000XM3", wf1000xm4 = "WF-1000XM4", wf1000xm5 = "WF-1000XM5"
        case wfc500 = "WF-C500", wfc700n = "WF-C700N", linkBudsS = "LinkBuds S", linkBuds = "LinkBuds"

        static func detect(_ name: String) -> Model? {
            let n = name.uppercased()
            // Longer names first so "LinkBuds S" isn't read as "LinkBuds".
            for m in [Model.wh1000xm3, .wh1000xm4, .wh1000xm5, .wh1000xm6, .wf1000xm3, .wf1000xm4, .wf1000xm5,
                      .wfc700n, .wfc500, .linkBudsS] where n.contains(m.rawValue.uppercased()) { return m }
            return name.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("LinkBuds") == .orderedSame ? .linkBuds : nil
        }

        var isHeadphones: Bool { rawValue.hasPrefix("WH-") }
        var hasANC: Bool { ![.wfc500, .linkBuds].contains(self) }
        var hasWindMode: Bool { [.wh1000xm3, .wh1000xm4, .wf1000xm3, .wf1000xm4].contains(self) }
        var hasSpeakToChat: Bool { [.wh1000xm4, .wh1000xm5, .wh1000xm6, .wf1000xm4, .wf1000xm5, .linkBuds, .linkBudsS].contains(self) }
        var hasEqualizer: Bool { self != .wh1000xm6 }
        var hasCase: Bool { !isHeadphones && self != .wfc500 }
        /// WF-C500 / WF-C700N report earbud batteries with a different type code.
        var usesDual2: Bool { self == .wfc500 || self == .wfc700n }
    }

    enum Kind: UInt8 { case ack = 0x01, command1 = 0x0C, command2 = 0x0E }

    let model: Model
    let state = BudsState()
    weak var transport: BudsTransport?

    private var buffer: [UInt8] = []
    private var seq: UInt8 = 0
    private var queue: [[UInt8]] = []
    private var inFlight = false
    private var timeout: Timer?
    private var v2 = true
    private var initialised = false
    private var ambientOn = false, ambientIsNC = false, focusOnVoice = false, ambientLevel = 10

    init(model: Model) { self.model = model }

    static func matches(_ name: String) -> Bool { Model.detect(name) != nil }

    var family: BudsFamily { .sony }
    var modelName: String { "Sony " + model.rawValue }
    var serviceUUIDs: [[UInt8]] {
        [UUIDBytes.from("956C7B26-D49A-4BA8-B03F-B17D393CB6E2"),   // V2
         UUIDBytes.from("96CC203E-5068-46AD-B32D-E316F5E069BA")]   // V1
    }

    var capabilities: Capabilities {
        var c = Capabilities()
        if model.hasANC {
            c.noiseModes = [.off, .anc, .ambient]
            c.ambientVolumeMax = 20
        }
        if model.hasEqualizer {
            c.eqPresets = [
                Choice(id: 0x00, title: "Off"), Choice(id: 0x10, title: "Bright"), Choice(id: 0x11, title: "Excited"),
                Choice(id: 0x12, title: "Mellow"), Choice(id: 0x13, title: "Relaxed"), Choice(id: 0x14, title: "Vocal"),
                Choice(id: 0x15, title: "Treble Boost"), Choice(id: 0x16, title: "Bass Boost"), Choice(id: 0x17, title: "Speech"),
            ]
        }
        c.detectConversations = model.hasSpeakToChat
        return c
    }

    // MARK: Framing

    static func encode(kind: Kind, seq: UInt8, payload: [UInt8]) -> [UInt8] {
        let n = UInt32(payload.count)
        var body: [UInt8] = [kind.rawValue, seq, UInt8(n >> 24), UInt8((n >> 16) & 0xFF), UInt8((n >> 8) & 0xFF), UInt8(n & 0xFF)]
        body += payload
        body.append(UInt8(body.reduce(0) { ($0 + Int($1)) & 0xFF }))
        var out: [UInt8] = [0x3E]
        for b in body {
            if b == 0x3C || b == 0x3D || b == 0x3E { out += [0x3D, b & 0xEF] } else { out.append(b) }
        }
        out.append(0x3C)
        return out
    }

    static func decode(_ buffer: inout [UInt8]) -> [(kind: UInt8, seq: UInt8, payload: [UInt8])] {
        var out: [(UInt8, UInt8, [UInt8])] = []
        while let start = buffer.firstIndex(of: 0x3E) {
            guard let end = buffer[(start + 1)...].firstIndex(of: 0x3C) else {
                buffer.removeFirst(start)
                break
            }
            let raw = buffer[(start + 1)..<end]
            buffer.removeFirst(end + 1)
            var body: [UInt8] = []
            var escape = false
            for b in raw {
                if escape { body.append(b | 0x10); escape = false } else if b == 0x3D { escape = true } else { body.append(b) }
            }
            guard body.count >= 7 else { continue }
            let len = Int(body[2]) << 24 | Int(body[3]) << 16 | Int(body[4]) << 8 | Int(body[5])
            guard body.count == 7 + len else { continue }
            let sum = UInt8(body.dropLast().reduce(0) { ($0 + Int($1)) & 0xFF })
            guard sum == body.last else { continue }
            out.append((body[0], body[1], Array(body[6..<(6 + len)])))
        }
        return out
    }

    // MARK: Queue (one command in flight; the device ACKs each one)

    private func enqueue(_ payload: [UInt8]) {
        queue.append(payload)
        pump()
    }

    private func pump() {
        guard !inFlight, !queue.isEmpty else { return }
        let p = queue.removeFirst()
        inFlight = true
        transport?.log("→ \(p.hex)")
        transport?.write(Self.encode(kind: .command1, seq: seq, payload: p))
        timeout?.invalidate()
        timeout = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            self?.inFlight = false
            self?.pump()
        }
    }

    // MARK: Lifecycle

    func start() {
        seq = 0
        initialised = false
        // Sony buds want a moment after the channel opens before the init request.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.enqueue([0x00, 0x00]) }
    }

    func stop() {
        timeout?.invalidate()
        queue.removeAll()
        inFlight = false
    }

    func refresh() {
        guard initialised else { return }
        requestBattery()
    }

    private func requestBattery() {
        if model.isHeadphones {
            enqueue([v2 ? 0x22 : 0x10, 0x00])
        } else {
            enqueue([v2 ? 0x22 : 0x10, model.usesDual2 ? 0x01 : (v2 ? 0x09 : 0x01)])
            if model.hasCase { enqueue([v2 ? 0x22 : 0x10, v2 ? 0x0A : 0x02]) }
        }
    }

    private var ambientParam: UInt8 { v2 ? (model.hasWindMode || model == .wfc700n ? 0x17 : 0x15) : 0x02 }

    private func afterInit() {
        initialised = true
        transport?.handshakeSucceeded()
        enqueue([0x04, 0x02])                                   // firmware
        requestBattery()
        if model.hasANC { enqueue([0x66, ambientParam]) }
        if model.hasEqualizer { enqueue([0x56, v2 ? 0x00 : 0x01]) }
        if model.hasSpeakToChat { enqueue([0xF6, v2 ? 0x0C : 0x05]) }
    }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (kind, s, payload) in Self.decode(&buffer) {
            if kind == Kind.ack.rawValue {
                timeout?.invalidate()
                seq = s
                inFlight = false
                pump()
                continue
            }
            guard !payload.isEmpty else { continue }
            // Acknowledge first, with the opposite sequence number.
            transport?.write(Self.encode(kind: .ack, seq: 1 &- s, payload: []))
            if kind == Kind.command1.rawValue { handle(payload) }
        }
    }

    func handle(_ p: [UInt8]) {
        transport?.log("← \(p.hex)")
        guard let code = p.first else { return }
        switch code {
        case 0x01 where !initialised:
            v2 = p.count >= 8
            transport?.log("Sony protocol \(v2 ? "V2" : "V1")")
            afterInit()
        case 0x05 where p.count > 3:
            let text = String(decoding: p[3...].prefix(Int(p[2])), as: UTF8.self)
            if !text.isEmpty { state.firmware = text }
        case 0x11, 0x13 where !v2:
            parseBattery(p, caseType: 0x02)
        case 0x23, 0x25 where v2:
            parseBattery(p, caseType: 0x0A)
        case 0x67, 0x69:
            parseAmbient(p)
        case 0x57, 0x59 where p.count >= 3:
            state.eqPreset = Int(p[2])
        case 0xF7, 0xF9:
            if !v2, p.count >= 4, p[1] == 0x05 { state.detectConversations = p[3] == 0x01 }
            if v2, p.count >= 3, p[1] == 0x0C { state.detectConversations = p[2] == 0x00 }
        default:
            break
        }
    }

    private func parseBattery(_ p: [UInt8], caseType: UInt8) {
        guard p.count >= 4 else { return }
        let level = { (b: UInt8) -> Int? in b == 0 ? nil : Int(min(b, 100)) }
        if p[1] == caseType {
            state.batteryCase = level(p[2]); state.chargingCase = p[3] == 0x01
        } else if p[1] == 0x00 {
            state.batteryLeft = level(p[2]); state.chargingLeft = p[3] == 0x01
        } else if p.count >= 6 {
            state.batteryLeft = level(p[2]); state.chargingLeft = p[3] == 0x01
            state.batteryRight = level(p[4]); state.chargingRight = p[5] == 0x01
        }
    }

    private func parseAmbient(_ p: [UInt8]) {
        if v2 {
            guard p.count >= 6, [0x15, 0x17, 0x22].contains(p[1]) else { return }
            ambientOn = p[3] == 0x01
            ambientIsNC = p[1] != 0x22 && p[4] == 0x00
        } else {
            guard p.count >= 8 else { return }
            ambientOn = p[2] == 0x01
            ambientIsNC = p[3] == 0x02 ? p[4] != 0x00 : p[4] == 0x01
        }
        focusOnVoice = p[p.count - 2] == 0x01
        ambientLevel = Int(p[p.count - 1])
        state.ambientVolume = ambientLevel
        state.noiseMode = !ambientOn ? .off : (ambientIsNC ? .anc : .ambient)
    }

    // MARK: Commands

    private func sendAmbient() {
        let level = UInt8(clamping: ambientIsNC ? 0 : ambientLevel)
        let focus: UInt8 = focusOnVoice ? 1 : 0
        if v2 {
            var p: [UInt8] = [0x68, ambientParam, 0x01, ambientOn ? 0x01 : 0x00, ambientIsNC ? 0x00 : 0x01]
            if model.hasWindMode { p.append(0x02) }
            p += [focus, level]
            enqueue(p)
        } else {
            let modeBits: UInt8 = ambientIsNC ? (model.hasWindMode ? 0x02 : 0x01) : 0x00
            enqueue([0x68, 0x02, ambientOn ? 0x11 : 0x00, model.hasWindMode ? 0x02 : 0x00, modeBits, 0x01, focus, level])
        }
    }

    func setNoiseMode(_ mode: NoiseMode) {
        state.noiseMode = mode
        ambientOn = mode != .off
        ambientIsNC = mode == .anc
        sendAmbient()
    }

    func setAmbientVolume(_ value: Int) {
        ambientLevel = max(0, min(20, value))
        state.ambientVolume = ambientLevel
        sendAmbient()
    }

    func setEqualizer(_ preset: Int) {
        state.eqPreset = preset
        enqueue([0x58, v2 ? 0x00 : 0x01, UInt8(preset), 0x00])
    }

    func setToggle(_ toggle: BudsToggle, _ on: Bool) {
        guard toggle == .detectConversations, model.hasSpeakToChat else { return }
        state.detectConversations = on
        enqueue(v2 ? [0xF8, 0x0C, on ? 0x00 : 0x01, 0x01] : [0xF8, 0x05, 0x01, on ? 0x01 : 0x00])
    }

    func setGesture(_ key: GestureKey, action: Int) {}
    func setFindBuds(_ on: Bool) {}
}
