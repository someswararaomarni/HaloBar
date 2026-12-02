import Foundation

/// JBL headphones and earbuds built on Airoha chips (e.g. Tune 770NC, AB156x), read over the chip's
/// "Airoha_APP" RFCOMM service using Airoha's RACE protocol.
///
/// Frame: 05 | type (5A request, 5B response, 5C/5D notification) | length (LE16 = id + payload) | id (LE16) | payload
/// Battery (0x0CD6) answers with an ack and then a notification [status, role, percent].
/// JBL's own commands for noise control and EQ aren't documented, so only read-only queries are sent.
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
    var capabilities: Capabilities { Capabilities() }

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

    private func send(_ id: UInt16, _ payload: [UInt8] = []) {
        transport?.log(String(format: "→ %04X ", id) + payload.hex)
        transport?.write(Self.frame(id, payload))
    }

    func start() {
        send(0x0CD6, [0x00])   // battery
        send(0x1E08)           // chip / firmware build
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
        case 0x1E08 where p.count > 1:
            // [status] then NUL-padded chip name, SDK name and build date.
            let fields = p.dropFirst().split(separator: 0).map { String(decoding: $0, as: UTF8.self) }.filter { !$0.isEmpty }
            if let chip = fields.first { state.firmware = fields.count > 2 ? "\(chip) · \(fields[2])" : chip }
        default:
            break
        }
    }

    func setNoiseMode(_ mode: NoiseMode) {}
    func setGesture(_ key: GestureKey, action: Int) {}
    func setFindBuds(_ on: Bool) {}
    func setToggle(_ toggle: BudsToggle, _ on: Bool) {}
}
