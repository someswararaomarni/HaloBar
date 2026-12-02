import Foundation

/// Nothing and CMF earbuds. Protocol as documented by Gadgetbridge's Nothing support.
///
/// Frame (little-endian): 55 | control (2) | command (2) | length (2) | fsn | payload | CRC-16/MODBUS (2)
/// The CRC covers the whole frame before it. Replies come back with command & 0x7FFF.
final class NothingDriver: BudsDriver {
    enum Model: String {
        case ear1 = "Nothing Ear (1)", ear2 = "Nothing Ear (2)", earA = "Nothing Ear (a)", earStick = "Nothing Ear (stick)"
        case cmfBuds2 = "CMF Buds 2", cmfBudsPro2 = "CMF Buds Pro 2", cmfBuds2Plus = "CMF Buds 2 Plus"

        static func detect(_ name: String) -> Model? {
            let n = name.lowercased()
            if n.contains("ear (1)") { return .ear1 }
            if n.contains("ear (2)") { return .ear2 }
            if n.contains("ear (a)") { return .earA }
            if n.contains("ear (stick)") { return .earStick }
            if n.hasPrefix("cmf buds 2 plus") { return .cmfBuds2Plus }
            if n == "cmf buds pro 2" { return .cmfBudsPro2 }
            if n == "cmf buds 2" { return .cmfBuds2 }
            return nil
        }

        /// Ear (a) and Ear (stick) number their frames; the others always send 0.
        var countsFrames: Bool { self == .earA || self == .earStick }
        var hasTransparency: Bool { ![.earA, .earStick].contains(self) }
        var hasAdaptive: Bool { self == .earA || self == .cmfBuds2Plus }
        var hasLowLatency: Bool { self == .earA || self == .cmfBuds2Plus }
        /// ANC strengths: High (01), Medium (02), Light (03).
        var ancStrengths: [UInt8] {
            switch self {
            case .earA: [0x01, 0x02]
            case .earStick: []
            case .cmfBuds2Plus: [0x01, 0x02, 0x03]
            default: [0x01, 0x03]
            }
        }
        var eqPresets: [UInt8] {
            switch self {
            case .cmfBuds2, .cmfBudsPro2: [0x07, 0x03, 0x01, 0x02, 0x04, 0x05]
            case .cmfBuds2Plus: [0x03, 0x01, 0x02, 0x04, 0x05]
            default: []
            }
        }
    }

    enum Mode: UInt8 { case high = 0x01, medium = 0x02, light = 0x03, adaptive = 0x04, off = 0x05, transparency = 0x07 }

    let model: Model
    let state = BudsState()
    weak var transport: BudsTransport?
    private var buffer: [UInt8] = []
    private var fsn: UInt8 = 0
    private var handshakeDone = false
    private var lastStrength: UInt8 = 0x01

    init(model: Model) { self.model = model }
    static func matches(_ name: String) -> Bool { Model.detect(name) != nil }

    var family: BudsFamily { .nothing }
    var modelName: String { model.rawValue }
    var serviceUUIDs: [[UInt8]] { [UUIDBytes.from("aeac4a03-dff5-498f-843a-34487cf133eb")] }

    var capabilities: Capabilities {
        var c = Capabilities()
        c.noiseModes = [.off, .anc]
        if model.hasTransparency { c.noiseModes.append(.ambient) }
        if model.hasAdaptive { c.noiseModes.append(.adaptive) }
        let names: [UInt8: String] = [0x01: "High", 0x02: "Medium", 0x03: "Light"]
        if model.ancStrengths.count > 1 {
            c.ancLevels = model.ancStrengths.reversed().map { Choice(id: Int($0), title: names[$0]!) }
        }
        let eqNames: [UInt8: String] = [0x01: "Rock", 0x02: "Electronic", 0x03: "Pop", 0x04: "Enhance Vocals", 0x05: "Classical", 0x07: "Dirac Opteo"]
        c.eqPresets = model.eqPresets.map { Choice(id: Int($0), title: eqNames[$0]!) }
        c.gameMode = model.hasLowLatency
        c.findBuds = true
        return c
    }

    // MARK: Framing

    static func crc16(_ data: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for b in data {
            crc ^= UInt16(b)
            for _ in 0..<8 { crc = crc & 1 != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1 }
        }
        return crc
    }

    static func encode(control: UInt16, command: UInt16, fsn: UInt8, payload: [UInt8]) -> [UInt8] {
        var f: [UInt8] = [0x55, UInt8(control & 0xFF), UInt8(control >> 8), UInt8(command & 0xFF), UInt8(command >> 8),
                          UInt8(payload.count & 0xFF), UInt8(payload.count >> 8), fsn]
        f += payload
        let crc = crc16(f)
        return f + [UInt8(crc & 0xFF), UInt8(crc >> 8)]
    }

    static func decode(_ buffer: inout [UInt8]) -> [(command: UInt16, payload: [UInt8])] {
        var out: [(UInt16, [UInt8])] = []
        while let start = buffer.firstIndex(of: 0x55) {
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 8 else { break }
            let control = UInt16(buffer[1]) | UInt16(buffer[2]) << 8
            let len = Int(buffer[5]) | Int(buffer[6]) << 8
            let total = 8 + len + (control & 0x20 != 0 ? 2 : 0)
            guard len < 1024 else { buffer.removeFirst(); continue }
            guard buffer.count >= total else { break }
            let command = (UInt16(buffer[3]) | UInt16(buffer[4]) << 8) | 0x8000
            out.append((command, Array(buffer[8..<(8 + len)])))
            buffer.removeFirst(total)
        }
        return out
    }

    private func send(_ command: UInt16, _ payload: [UInt8] = [], control: UInt16 = 0x0120) {
        var ctl = control
        if model.countsFrames { ctl |= 0x40 }
        transport?.log(String(format: "→ %04X ", command) + payload.hex)
        transport?.write(Self.encode(control: ctl, command: command, fsn: fsn, payload: payload))
        if model.countsFrames { fsn = fsn >= 0xFD ? 0 : fsn + 1 }
    }

    // MARK: Lifecycle

    func start() {
        fsn = 0
        send(0xC042)                       // firmware
        send(0xC007, control: 0x5120)      // battery
        send(0xC01E)                       // noise mode
        if !model.eqPresets.isEmpty { send(0xC050) }
        if model.hasLowLatency { send(0xC041) }
    }

    func refresh() { send(0xC007, control: 0x5120) }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (command, payload) in Self.decode(&buffer) {
            if !handshakeDone { handshakeDone = true; transport?.handshakeSucceeded() }
            handle(command, payload)
        }
    }

    func handle(_ command: UInt16, _ p: [UInt8]) {
        transport?.log(String(format: "← %04X ", command) + p.hex)
        switch command {
        case 0xE001, 0xC007 where !p.isEmpty:
            // [count, (index, value)…]: index 2 left, 3 right, 4 case; value bit 7 = charging, low 7 bits = %.
            var i = 1
            var remaining = Int(p[0])
            while remaining > 0, i + 1 < p.count {
                let level = Int(p[i + 1] & 0x7F), charging = p[i + 1] & 0x80 != 0
                switch p[i] {
                case 0x02: state.batteryLeft = level; state.chargingLeft = charging
                case 0x03: state.batteryRight = level; state.chargingRight = charging
                case 0x04: state.batteryCase = level; state.chargingCase = charging
                default: break
                }
                i += 2
                remaining -= 1
            }
        case 0xC01E, 0xE003 where p.count >= 3 && p[0] == 0x01:
            switch Mode(rawValue: p[1]) {
            case .off: state.noiseMode = .off
            case .transparency: state.noiseMode = .ambient
            case .adaptive: state.noiseMode = .adaptive
            case .some(let m): state.noiseMode = .anc; state.ancLevel = Int(m.rawValue); lastStrength = m.rawValue
            case nil: break
            }
        case 0xC041 where !p.isEmpty:
            state.gameMode = p[0] == 0x01
        case 0xC050 where !p.isEmpty:
            state.eqPreset = Int(p[0])
        case 0xC042:
            let fw = String(decoding: p, as: UTF8.self).trimmingCharacters(in: .controlCharacters.union(.whitespaces))
            if !fw.isEmpty { state.firmware = fw }
        default:
            break
        }
    }

    // MARK: Commands

    private func setMode(_ m: Mode) { send(0xF00F, [0x01, m.rawValue, 0x00]) }

    func setNoiseMode(_ mode: NoiseMode) {
        state.noiseMode = mode
        switch mode {
        case .off: setMode(.off)
        case .ambient: setMode(.transparency)
        case .adaptive: setMode(.adaptive)
        case .anc: setMode(Mode(rawValue: lastStrength) ?? .high)
        }
    }

    func setAncLevel(_ level: Int) {
        lastStrength = UInt8(level)
        state.ancLevel = level
        state.noiseMode = .anc
        setMode(Mode(rawValue: UInt8(level)) ?? .high)
    }

    func setEqualizer(_ preset: Int) {
        state.eqPreset = preset
        send(0xF01D, [UInt8(preset), 0x00])
    }

    func setFindBuds(_ on: Bool) {
        state.findingBuds = on
        send(0xF002, [on ? 0x01 : 0x00])
    }

    func setToggle(_ toggle: BudsToggle, _ on: Bool) {
        guard toggle == .gameMode, model.hasLowLatency else { return }
        state.gameMode = on
        send(0xF040, [on ? 0x01 : 0x02])
    }

    func setGesture(_ key: GestureKey, action: Int) {}
}
