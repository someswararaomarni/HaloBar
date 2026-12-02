import Foundation

/// Google Pixel Buds (A-Series, Pro, Pro 2, 2a) over the Fast Pair "Message Stream" RFCOMM service.
///
/// Message: group (1) | code (1) | length (BE16) | data. Battery arrives unprompted as group 0x03 code 0x03:
/// [left, right, case] where 0–100 is a percentage (bit 7 = charging per the Fast Pair spec),
/// 0xFF means unknown / no bud in the case.
///
/// Changing noise control needs a message signed with the account key the buds share with your Google
/// account, which a Mac doesn't have, so this driver only reads battery.
final class PixelDriver: BudsDriver {
    let name: String
    let state = BudsState()
    weak var transport: BudsTransport?
    private var buffer: [UInt8] = []
    private var handshakeDone = false

    init(name: String) { self.name = name }

    static func matches(_ name: String) -> Bool { name.lowercased().contains("pixel buds") }

    var family: BudsFamily { .pixel }
    var modelName: String { name }
    var serviceUUIDs: [[UInt8]] { [UUIDBytes.from("df21fe2c-2515-4fdb-8886-f12c4d67927c")] }
    var capabilities: Capabilities { Capabilities() }

    static func decode(_ buffer: inout [UInt8]) -> [(group: UInt8, code: UInt8, data: [UInt8])] {
        var out: [(UInt8, UInt8, [UInt8])] = []
        while buffer.count >= 4 {
            let len = Int(buffer[2]) << 8 | Int(buffer[3])
            guard len < 1024 else { buffer.removeAll(); break }
            guard buffer.count >= 4 + len else { break }
            out.append((buffer[0], buffer[1], Array(buffer[4..<(4 + len)])))
            buffer.removeFirst(4 + len)
        }
        return out
    }

    func start() {}

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (group, code, data) in Self.decode(&buffer) {
            if !handshakeDone { handshakeDone = true; transport?.handshakeSucceeded() }
            handle(group, code, data)
        }
    }

    func handle(_ group: UInt8, _ code: UInt8, _ d: [UInt8]) {
        transport?.log(String(format: "← %02X %02X ", group, code) + d.hex)
        guard group == 0x03, code == 0x03, d.count >= 3 else { return }
        func level(_ b: UInt8) -> (Int?, Bool) {
            if b == 0xFF || b == 0xE4 { return (nil, false) }
            let v = Int(b & 0x7F)
            return v <= 100 ? (v, b & 0x80 != 0) : (nil, false)
        }
        (state.batteryLeft, state.chargingLeft) = level(d[0])
        (state.batteryRight, state.chargingRight) = level(d[1])
        (state.batteryCase, state.chargingCase) = level(d[2])
        // Gadgetbridge notes a bud reports 0xE4 while it sits in the case.
        state.wearLeft = d[0] == 0xE4 ? .inCase : .unknown
        state.wearRight = d[1] == 0xE4 ? .inCase : .unknown
    }

    func setNoiseMode(_ mode: NoiseMode) {}
    func setGesture(_ key: GestureKey, action: Int) {}
    func setFindBuds(_ on: Bool) {}
    func setToggle(_ toggle: BudsToggle, _ on: Bool) {}
}
