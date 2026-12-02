import Foundation

/// Anker Soundcore earbuds and headphones. Framing and commands as documented by the OpenSCQ30 project.
///
/// Outgoing: 08 EE 00 00 00 | command (2) | length (LE16, whole packet) | body | checksum
/// Incoming: 09 FF 00 00 01 | …same…   Checksum = sum of every preceding byte, mod 256.
///
/// The full state reply's layout differs per model and isn't documented, so this driver uses the
/// battery / charging / firmware pushes and sends sound-mode changes; EQ isn't supported yet.
final class SoundcoreDriver: BudsDriver {
    let name: String
    let state = BudsState()
    weak var transport: BudsTransport?
    private var buffer: [UInt8] = []
    private var handshakeDone = false

    // Current sound-mode bytes: ambient (00 NC, 01 transparency, 02 normal), NC mode, transparency mode, custom NC.
    private var ambient: UInt8 = 0x02, ncMode: UInt8 = 0x02, transparencyMode: UInt8 = 0x00

    init(name: String) { self.name = name }

    static func matches(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("soundcore") || n.contains("anker") || n.hasPrefix("liberty") || n.hasPrefix("life ")
            || n.hasPrefix("space a40") || n.hasPrefix("space q45") || n.hasPrefix("life q")
    }

    /// Models with noise cancelling, by the names they advertise (from OpenSCQ30's model list).
    var hasANC: Bool {
        let n = name.lowercased()
        return ["life q30", "life q35", "q30", "q35", "life tune", "liberty air 2 pro", "space a40", "space q45",
                "liberty 4 nc", "liberty 4", "life note 3", "life dot 2 nc", "p40i", "p30i", "r50i nc", "life p3"]
            .contains { n.contains($0) } && !n.contains("note 3s")
    }

    var family: BudsFamily { .soundcore }
    var modelName: String { name }
    var serviceUUIDs: [[UInt8]] { [UUIDBytes.serialPort] }
    /// Soundcore's vendor RFCOMM services all share the 0cf12d31-fac3-4553-bd80-d6832e7xxxxx prefix.
    var preferredServiceNames: [String] { [] }

    var capabilities: Capabilities {
        var c = Capabilities()
        if hasANC {
            c.noiseModes = [.off, .anc, .ambient]
            c.ancLevels = [Choice(id: 0x00, title: "Transport"), Choice(id: 0x02, title: "Indoor"), Choice(id: 0x01, title: "Outdoor")]
        }
        return c
    }

    // MARK: Framing

    static func encode(_ cmd: (UInt8, UInt8), _ body: [UInt8] = []) -> [UInt8] {
        let len = 10 + body.count
        var p: [UInt8] = [0x08, 0xEE, 0x00, 0x00, 0x00, cmd.0, cmd.1, UInt8(len & 0xFF), UInt8(len >> 8)] + body
        p.append(UInt8(p.reduce(0) { ($0 + Int($1)) & 0xFF }))
        return p
    }

    static func decode(_ buffer: inout [UInt8]) -> [(cmd: (UInt8, UInt8), body: [UInt8])] {
        var out: [((UInt8, UInt8), [UInt8])] = []
        let header: [UInt8] = [0x09, 0xFF, 0x00, 0x00, 0x01]
        while buffer.count >= 10 {
            guard let start = (0...(buffer.count - 5)).first(where: { Array(buffer[$0..<($0 + 5)]) == header }) else {
                buffer.removeFirst(buffer.count - 4)
                break
            }
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 9 else { break }
            let len = Int(buffer[7]) | Int(buffer[8]) << 8
            guard len >= 10, len < 4096 else { buffer.removeFirst(); continue }
            guard buffer.count >= len else { break }
            let packet = Array(buffer[0..<len])
            buffer.removeFirst(len)
            let sum = UInt8(packet.dropLast().reduce(0) { ($0 + Int($1)) & 0xFF })
            guard sum == packet.last else { continue }
            out.append(((packet[5], packet[6]), Array(packet[9..<(len - 1)])))
        }
        return out
    }

    private func send(_ cmd: (UInt8, UInt8), _ body: [UInt8] = []) {
        transport?.log(String(format: "→ %02X %02X ", cmd.0, cmd.1) + body.hex)
        transport?.write(Self.encode(cmd, body))
    }

    // MARK: Lifecycle

    func start() {
        send((0x01, 0x01))   // request state
        send((0x01, 0x05))   // serial number and firmware
    }

    func refresh() { send((0x01, 0x01)) }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (cmd, body) in Self.decode(&buffer) {
            if !handshakeDone { handshakeDone = true; transport?.handshakeSucceeded() }
            handle(cmd, body)
        }
    }

    func handle(_ cmd: (UInt8, UInt8), _ b: [UInt8]) {
        transport?.log(String(format: "← %02X %02X ", cmd.0, cmd.1) + b.hex)
        switch cmd {
        case (0x01, 0x03):   // battery level, 0–5 steps
            if b.count == 1 { state.batteryLeft = Int(b[0]) * 20 }
            if b.count >= 2 { state.batteryLeft = Int(b[0]) * 20; state.batteryRight = Int(b[1]) * 20 }
        case (0x01, 0x04):   // charging
            if b.count >= 1 { state.chargingLeft = b[0] == 1 }
            if b.count >= 2 { state.chargingRight = b[1] == 1 }
        case (0x01, 0x05) where b.count >= 5:
            if let fw = String(bytes: b.prefix(5), encoding: .ascii) { state.firmware = fw }
        default:
            break
        }
    }

    // MARK: Commands

    private func sendSoundModes() { send((0x06, 0x81), [ambient, ncMode, transparencyMode, 0x00]) }

    func setNoiseMode(_ mode: NoiseMode) {
        state.noiseMode = mode
        ambient = switch mode { case .anc: 0x00; case .ambient: 0x01; default: 0x02 }
        if state.ancLevel == nil { state.ancLevel = Int(ncMode) }
        sendSoundModes()
    }

    func setAncLevel(_ level: Int) {
        state.ancLevel = level
        state.noiseMode = .anc
        ncMode = UInt8(level)
        ambient = 0x00
        sendSoundModes()
    }

    func setGesture(_ key: GestureKey, action: Int) {}
    func setFindBuds(_ on: Bool) {}
    func setToggle(_ toggle: BudsToggle, _ on: Bool) {}
}
