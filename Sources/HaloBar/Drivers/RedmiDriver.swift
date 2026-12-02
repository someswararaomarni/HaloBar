import Foundation

/// Xiaomi / Redmi Buds over RFCOMM, protocol as documented by Gadgetbridge.
///
/// Frame: FE DC BA | type | opcode | length (BE16) | [00 in responses] | seq | payload | EF
/// Type 0xC4 = phone request, 0x04 = response; anything with bit 0x40 set is a request.
/// The buds only accept commands after a challenge–response handshake (see RedmiAuth).
final class RedmiDriver: BudsDriver {
    enum Op: UInt8 {
        case deviceInfo = 0x02, anc = 0x08, runInfo = 0x09, reportStatus = 0x0E
        case authChallenge = 0x50, authConfirm = 0x51, setConfig = 0xF2, getConfig = 0xF3, notifyConfig = 0xF4
    }
    static let phoneRequest: UInt8 = 0xC4, response: UInt8 = 0x04

    let name: String
    let state = BudsState()
    weak var transport: BudsTransport?
    private var buffer: [UInt8] = []
    private var seq: UInt8 = 0
    private var authenticated = false
    private var reportedHandshake = false
    private var ancStrength: UInt8 = 0x00

    init(name: String) { self.name = name }

    static func matches(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("redmi buds") || n.contains("xiaomi buds") || n.contains("redmi airdots")
    }

    /// Active / Lite models use environmental call noise reduction only, no ANC.
    var hasANC: Bool {
        let n = name.lowercased()
        return !(n.contains("active") || n.contains("lite") || n.contains("airdots"))
    }

    var family: BudsFamily { .xiaomi }
    var modelName: String { name }
    var serviceUUIDs: [[UInt8]] { [UUIDBytes.from("0000fd2d-0000-1000-8000-00805f9b34fb"), UUIDBytes.serialPort] }

    var capabilities: Capabilities {
        var c = Capabilities()
        if hasANC {
            c.noiseModes = [.off, .anc, .ambient]
            c.ancLevels = [Choice(id: 0x01, title: "Light"), Choice(id: 0x00, title: "Balanced"), Choice(id: 0x02, title: "Deep")]
        }
        c.eqPresets = [Choice(id: 0x00, title: "Standard"), Choice(id: 0x05, title: "Bass"),
                       Choice(id: 0x06, title: "Treble"), Choice(id: 0x01, title: "Voice")]
        c.findBuds = true
        return c
    }

    // MARK: Framing

    static func encode(type: UInt8, op: UInt8, seq: UInt8, payload: [UInt8]) -> [UInt8] {
        let isResponse = type & 0x40 == 0
        let len = payload.count + (isResponse ? 2 : 1)
        var f: [UInt8] = [0xFE, 0xDC, 0xBA, type, op, UInt8(len >> 8), UInt8(len & 0xFF)]
        if isResponse { f.append(0x00) }
        return f + [seq] + payload + [0xEF]
    }

    static func decode(_ buffer: inout [UInt8]) -> [(type: UInt8, op: UInt8, seq: UInt8, payload: [UInt8])] {
        var out: [(UInt8, UInt8, UInt8, [UInt8])] = []
        while buffer.count >= 9 {
            guard let start = (0...(buffer.count - 3)).first(where: { buffer[$0] == 0xFE && buffer[$0 + 1] == 0xDC && buffer[$0 + 2] == 0xBA }) else {
                buffer.removeFirst(buffer.count - 2)
                break
            }
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 7 else { break }
            let len = Int(buffer[5]) << 8 | Int(buffer[6])
            let total = 7 + len + 1
            guard len >= 1, len < 2048 else { buffer.removeFirst(); continue }
            guard buffer.count >= total else { break }
            let type = buffer[3], op = buffer[4]
            let isResponse = type & 0x40 == 0
            let body = Array(buffer[7..<(7 + len)])
            buffer.removeFirst(total)
            if isResponse {
                guard body.count >= 2 else { continue }
                out.append((type, op, body[1], Array(body.dropFirst(2))))
            } else {
                out.append((type, op, body[0], Array(body.dropFirst())))
            }
        }
        return out
    }

    private func send(_ type: UInt8, _ op: Op, _ payload: [UInt8], seq s: UInt8? = nil) {
        let useSeq = s ?? seq
        if s == nil { seq &+= 1 }
        transport?.log(String(format: "→ %02X %02X ", type, op.rawValue) + payload.hex)
        transport?.write(Self.encode(type: type, op: op.rawValue, seq: useSeq, payload: payload))
    }

    // MARK: Lifecycle

    func start() {
        seq = 0
        authenticated = false
        var challenge = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, 16, &challenge)
        send(Self.phoneRequest, .authChallenge, [0x01] + challenge)
    }

    func refresh() {
        guard authenticated else { return }
        send(Self.phoneRequest, .deviceInfo, [0xFF, 0xFF, 0xFF, 0xFF])
    }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (type, op, s, payload) in Self.decode(&buffer) {
            // Any well-formed frame proves this is the right channel; the handshake follows.
            if !reportedHandshake { reportedHandshake = true; transport?.handshakeSucceeded() }
            handle(type, op, s, payload)
        }
    }

    private func afterAuth() {
        authenticated = true
        send(Self.phoneRequest, .deviceInfo, [0xFF, 0xFF, 0xFF, 0xFF])
        send(Self.phoneRequest, .runInfo, [0xFF, 0xFF, 0xFF, 0xFF])
        for config: UInt8 in [0x0B, 0x07] { send(Self.phoneRequest, .getConfig, [0x00, config]) }
    }

    func handle(_ type: UInt8, _ opByte: UInt8, _ s: UInt8, _ p: [UInt8]) {
        transport?.log(String(format: "← %02X %02X ", type, opByte) + p.hex)
        let isResponse = type & 0x40 == 0
        guard let op = Op(rawValue: opByte) else { return }
        switch op {
        case .authChallenge:
            if isResponse {
                // The buds answered our challenge; Gadgetbridge doesn't verify it either.
                send(Self.phoneRequest, .authConfirm, [0x01, 0x00])
            } else if p.count >= 17 {
                let answer = RedmiAuth.response(to: Array(p[1...16]))
                send(Self.response, .authChallenge, [0x01] + answer, seq: s)
            }
        case .authConfirm where !isResponse:
            send(Self.response, .authConfirm, [0x01], seq: s)
            afterAuth()
        case .deviceInfo where isResponse:
            parseTLVs(p) { index, data in
                if index == 0x07, data.count >= 3 { applyBattery(data) }
                if index == 0x01, !data.isEmpty {
                    // Each nibble is one version digit: Redmi Buds 5C sends 10 47 for 1.0.4.7.
                    state.firmware = data.prefix(4).flatMap { [String($0 >> 4), String($0 & 0x0F)] }.joined(separator: ".")
                }
            }
        case .reportStatus:
            parseTLVs(p) { index, data in if index == 0x00, data.count >= 3 { applyBattery(data) } }
            if !isResponse { send(Self.response, .reportStatus, [], seq: s) }
        case .getConfig, .notifyConfig:
            parseConfig(p)
            if op == .notifyConfig, !isResponse { send(Self.response, .notifyConfig, [], seq: s) }
        default:
            break
        }
    }

    /// Entries of [len][index][data…] where len counts index + data.
    private func parseTLVs(_ p: [UInt8], _ each: (UInt8, [UInt8]) -> Void) {
        walkTLVs(p, from: 0, each)
        walkTLVs(p, from: 1, each)   // in case the reply starts with a status byte
    }

    private func walkTLVs(_ p: [UInt8], from start: Int, _ each: (UInt8, [UInt8]) -> Void) {
        var i = start
        while i + 1 < p.count {
            let len = Int(p[i])
            guard len >= 1, i + 1 + len <= p.count else { break }
            each(p[i + 1], Array(p[(i + 2)..<(i + 1 + len)]))
            i += 1 + len
        }
    }

    /// Config entries are [len][00][config][data…].
    private func parseConfig(_ p: [UInt8]) {
        var i = 0
        while i + 2 < p.count {
            let len = Int(p[i])
            guard len >= 2, i + 1 + len <= p.count else { break }
            let config = p[i + 2], data = Array(p[(i + 3)..<(i + 1 + len)])
            switch config {
            case 0x0B where data.count >= 2:   // mode, then the strength for that mode
                switch data[0] {
                case 0x01: state.noiseMode = .anc; state.ancLevel = Int(data[1]); ancStrength = data[1]
                case 0x02: state.noiseMode = .ambient
                default: state.noiseMode = .off
                }
            case 0x07 where !data.isEmpty:
                state.eqPreset = Int(data[0])
            default: break
            }
            i += 1 + len
        }
    }

    private func applyBattery(_ d: [UInt8]) {
        func level(_ b: UInt8) -> (Int?, Bool) { b == 0xFF ? (nil, false) : (Int(b & 0x7F), b & 0x80 != 0) }
        (state.batteryLeft, state.chargingLeft) = level(d[0])
        (state.batteryRight, state.chargingRight) = level(d[1])
        (state.batteryCase, state.chargingCase) = level(d[2])
    }

    // MARK: Commands

    func setNoiseMode(_ mode: NoiseMode) {
        state.noiseMode = mode
        let v: UInt8 = switch mode { case .anc: 0x01; case .ambient: 0x02; default: 0x00 }
        send(Self.phoneRequest, .anc, [0x02, 0x04, v])
    }

    func setAncLevel(_ level: Int) {
        state.ancLevel = level
        ancStrength = UInt8(level)
        if state.noiseMode != .anc { setNoiseMode(.anc) }
        send(Self.phoneRequest, .setConfig, [0x04, 0x00, 0x0B, 0x01, UInt8(level)])
    }

    func setEqualizer(_ preset: Int) {
        state.eqPreset = preset
        send(Self.phoneRequest, .setConfig, [0x03, 0x00, 0x07, UInt8(preset)])
    }

    func setFindBuds(_ on: Bool) {
        state.findingBuds = on
        send(Self.phoneRequest, .setConfig, [0x04, 0x00, 0x09, 0x00, 0x03])
        if on { send(Self.phoneRequest, .setConfig, [0x04, 0x00, 0x09, 0x01, 0x03]) }
    }

    func setGesture(_ key: GestureKey, action: Int) {}
    func setToggle(_ toggle: BudsToggle, _ on: Bool) {}
}
