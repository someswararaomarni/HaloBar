import Foundation

/// Huawei FreeBuds and Honor earbuds. Protocol as documented by the OpenFreebuds project.
///
/// Packet: 5A | length (BE16 = body + 1) | 00 | command (2) | TLVs [type, len, value…] | CRC-16/XMODEM (BE)
/// The CRC covers everything before it. Read requests send each wanted TLV with an empty value.
final class HuaweiDriver: BudsDriver {
    let name: String
    let state = BudsState()
    weak var transport: BudsTransport?
    private var buffer: [UInt8] = []
    private var handshakeDone = false
    private var ancMode: UInt8 = 0

    init(name: String) { self.name = name }

    static func matches(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("freebuds") || n.contains("freeclip") || n.contains("honor earbuds") || n.contains("freelace")
    }

    var family: BudsFamily { .huawei }
    var modelName: String { name }
    var serviceUUIDs: [[UInt8]] { [UUIDBytes.serialPort] }
    /// OpenFreebuds talks to RFCOMM channel 16 directly.
    var fixedChannels: [UInt8] { [16] }

    /// Noise control appears once the buds answer the ANC query, so models without ANC (FreeBuds SE, 4i lite…) stay clean.
    var capabilities: Capabilities {
        var c = Capabilities()
        if state.reportedFeatures.contains(.anc) {
            c.noiseModes = [.off, .anc, .ambient]
            c.ancLevels = [Choice(id: 1, title: "Comfort"), Choice(id: 0, title: "Normal"), Choice(id: 2, title: "Ultra")]
        }
        return c
    }

    // MARK: Framing

    static func encode(_ cmd: (UInt8, UInt8), _ tlvs: [(UInt8, [UInt8])]) -> [UInt8] {
        var body: [UInt8] = [cmd.0, cmd.1]
        for (t, v) in tlvs { body += [t, UInt8(v.count)] + v }
        let len = body.count + 1
        var p: [UInt8] = [0x5A, UInt8(len >> 8), UInt8(len & 0xFF), 0x00] + body
        let crc = SamsungDriver.crc16(p)   // same CRC-16/XMODEM
        p += [UInt8(crc >> 8), UInt8(crc & 0xFF)]
        return p
    }

    static func decode(_ buffer: inout [UInt8]) -> [(cmd: (UInt8, UInt8), tlvs: [UInt8: [UInt8]])] {
        var out: [((UInt8, UInt8), [UInt8: [UInt8]])] = []
        while let start = buffer.firstIndex(of: 0x5A) {
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 6 else { break }
            let len = Int(buffer[1]) << 8 | Int(buffer[2])
            let total = len + 5
            guard len >= 3, len < 2048, buffer[3] == 0x00 else { buffer.removeFirst(); continue }
            guard buffer.count >= total else { break }
            let packet = Array(buffer[0..<total])
            buffer.removeFirst(total)
            var tlvs: [UInt8: [UInt8]] = [:]
            var i = 6
            while i + 1 < total - 2 {
                let t = packet[i], l = Int(packet[i + 1])
                guard i + 2 + l <= total - 2 else { break }
                tlvs[t] = Array(packet[(i + 2)..<(i + 2 + l)])
                i += 2 + l
            }
            out.append(((packet[4], packet[5]), tlvs))
        }
        return out
    }

    private func send(_ cmd: (UInt8, UInt8), _ tlvs: [(UInt8, [UInt8])]) {
        transport?.log(String(format: "→ %02X %02X ", cmd.0, cmd.1) + tlvs.map { "\($0.0):\($0.1.hex)" }.joined(separator: " "))
        transport?.write(Self.encode(cmd, tlvs))
    }

    private func readBattery() { send((0x01, 0x08), [(1, []), (2, []), (3, [])]) }
    private func readAnc() { send((0x2B, 0x2A), [(1, []), (2, [])]) }

    // MARK: Lifecycle

    func start() {
        send((0x01, 0x07), [(7, []), (15, [])])   // software version, model
        readBattery()
        readAnc()
    }

    func refresh() { readBattery() }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (cmd, tlvs) in Self.decode(&buffer) {
            if !handshakeDone { handshakeDone = true; transport?.handshakeSucceeded() }
            handle(cmd, tlvs)
        }
    }

    func handle(_ cmd: (UInt8, UInt8), _ t: [UInt8: [UInt8]]) {
        transport?.log(String(format: "← %02X %02X ", cmd.0, cmd.1) + t.keys.sorted().map { "\($0):\(t[$0]!.hex)" }.joined(separator: " "))
        switch cmd {
        case (0x01, 0x08), (0x01, 0x27):
            if let lrc = t[2], lrc.count >= 3 {
                state.batteryLeft = lrc[0] == 0 ? nil : Int(lrc[0])
                state.batteryRight = lrc[1] == 0 ? nil : Int(lrc[1])
                state.batteryCase = lrc[2] == 0 ? nil : Int(lrc[2])
            } else if let g = t[1]?.first {
                state.batteryLeft = Int(g)
            }
            if let c = t[3], !c.isEmpty { state.chargingCase = c.contains(0x01) }
        case (0x2B, 0x2A):
            guard let v = t[1], v.count >= 2 else { return }
            state.reportedFeatures.insert(.anc)
            ancMode = v[1]
            switch v[1] {
            case 1: state.noiseMode = .anc; state.ancLevel = Int(v[0])
            case 2: state.noiseMode = .ambient
            default: state.noiseMode = .off
            }
        case (0x2B, 0x03), (0x2B, 0x04):
            readAnc()
        case (0x01, 0x07):
            if let fw = t[7], let s = String(bytes: fw, encoding: .utf8), !s.isEmpty { state.firmware = s }
        default:
            break
        }
    }

    // MARK: Commands

    func setNoiseMode(_ mode: NoiseMode) {
        state.noiseMode = mode
        ancMode = switch mode { case .anc: 1; case .ambient: 2; default: 0 }
        send((0x2B, 0x04), [(1, [ancMode, 0xFF])])
    }

    func setAncLevel(_ level: Int) {
        state.ancLevel = level
        state.noiseMode = .anc
        ancMode = 1
        send((0x2B, 0x04), [(1, [1, UInt8(level)])])
    }

    func setGesture(_ key: GestureKey, action: Int) {}
    func setFindBuds(_ on: Bool) {}
    func setToggle(_ toggle: BudsToggle, _ on: Bool) {}
}
