import Foundation
import IOBluetooth

/// `HaloBar --race-probe <file> <name filter> <channel>`: sends two read-only Airoha RACE queries
/// (battery 0x0CD6, build version 0x1E08) and records the replies. Used to study unsupported Airoha buds.
final class RaceProbe: NSObject, IOBluetoothRFCOMMChannelDelegate {
    static var shared: RaceProbe?
    private var lines: [String] = []
    private var out = ""
    private var channel: IOBluetoothRFCOMMChannel?

    static func frame(_ id: UInt16, _ payload: [UInt8]) -> [UInt8] {
        let len = 2 + payload.count
        return [0x05, 0x5A, UInt8(len & 0xFF), UInt8(len >> 8), UInt8(id & 0xFF), UInt8(id >> 8)] + payload
    }

    static func runIfRequested() {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--race-probe"), a.count > i + 3, let ch = UInt8(a[i + 3]) else { return }
        let p = RaceProbe()
        p.out = a[i + 1]
        let filter = a[i + 2].lowercased()
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let d = paired.first(where: { ($0.name ?? "").lowercased().contains(filter) && $0.isConnected() }) else {
            p.lines.append("no connected device matching \(filter)"); p.finish(); return
        }
        shared = p
        var c: IOBluetoothRFCOMMChannel?
        let r = d.openRFCOMMChannelAsync(&c, withChannelID: ch, delegate: p)
        p.lines.append("open ch \(ch): \(String(format: "0x%08X", r))")
        p.channel = c
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { p.finish() }
    }

    private func finish() {
        channel?.setDelegate(nil); channel?.close()
        try? lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
        exit(0)
    }

    private var sent = false
    func rfcommChannelOpenComplete(_ c: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        lines.append("opened \(String(format: "0x%08X", status))")
        guard status == kIOReturnSuccess, !sent else { return }
        sent = true
        for (label, f) in [("battery", Self.frame(0x0CD6, [0x00])), ("build version", Self.frame(0x1E08, []))] {
            var b = f
            _ = b.withUnsafeMutableBytes { c.writeSync($0.baseAddress, length: UInt16($0.count)) }
            lines.append("sent \(label): \(f.hex)")
            Thread.sleep(forTimeInterval: 0.4)
        }
    }

    func rfcommChannelData(_ c: IOBluetoothRFCOMMChannel!, data: UnsafeMutableRawPointer!, length: Int) {
        let bytes = Array(UnsafeRawBufferPointer(start: data, count: length))
        let text = String(decoding: bytes.filter { $0 >= 0x20 && $0 < 0x7F }, as: UTF8.self)
        lines.append("RECV \(bytes.hex)   \(text)")
    }

    func rfcommChannelClosed(_ c: IOBluetoothRFCOMMChannel!) { lines.append("closed by headset") }
}
