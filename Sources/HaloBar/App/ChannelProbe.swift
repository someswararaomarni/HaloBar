import Foundation
import IOBluetooth

/// `HaloBar --probe-channels <file> <ch,ch,...>`: opens each RFCOMM channel on the connected OPPO-family buds,
/// sends a battery request, and records what comes back. Firmware-update channels must not be listed.
final class ChannelProbe: NSObject, IOBluetoothRFCOMMChannelDelegate {
    static var shared: ChannelProbe?
    private var device: IOBluetoothDevice!
    private var channels: [UInt8] = []
    private var current: IOBluetoothRFCOMMChannel?
    private var currentID: UInt8 = 0
    private var lines: [String] = []
    private var out = ""

    static func runIfRequested() {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--probe-channels"), a.count > i + 2 else { return }
        let p = ChannelProbe()
        p.out = a[i + 1]
        p.channels = a[i + 2].split(separator: ",").compactMap { UInt8($0) }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let d = paired.first(where: { OppoDriver.matches($0.name ?? "") && $0.isConnected() }) else {
            p.lines.append("no connected OPPO-family device"); p.finish(); return
        }
        p.device = d
        shared = p
        p.next()
    }

    private func finish() {
        try? lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
        exit(0)
    }

    private func next() {
        current?.setDelegate(nil); current?.close(); current = nil
        guard !channels.isEmpty else { finish(); return }
        currentID = channels.removeFirst()
        var ch: IOBluetoothRFCOMMChannel?
        let r = device.openRFCOMMChannelAsync(&ch, withChannelID: currentID, delegate: self)
        lines.append("ch \(currentID): open request \(String(format: "0x%08X", r))")
        if r != kIOReturnSuccess { next(); return }
        current = ch
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self, id = currentID] in
            guard let self, self.currentID == id else { return }
            self.lines.append("ch \(id): done")
            self.next()
        }
    }

    func rfcommChannelOpenComplete(_ c: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        lines.append("ch \(currentID): opened \(String(format: "0x%08X", status)) mtu=\(c.getMTU())")
        guard status == kIOReturnSuccess else { return }
        let reqs: [(UInt16, [UInt8], String)] = [
            (0x0106, [], "battery"), (0x0105, [], "firmware"),
            (0x010C, [0x01, 0x01], "anc mode"), (0x0108, [0x02, 0x03, 0x01], "touch"),
            (0x010D, [3, 0x06, 0x11, 0x18], "misc"), (0x0109, [], "wear status"),
            (0x0112, [], "multipoint devices"),
            (0x010C, [0x02, 0x01], "anc cycle modes"), (0x010C, [0x04, 0x01], "anc dynamic level"),
        ]
        for (n, (cmd, payload, label)) in reqs.enumerated() {
            Thread.sleep(forTimeInterval: 0.25)
            var f = OppoDriver.encode(cmd: cmd, seq: UInt8(n), payload: payload)
            let w = f.withUnsafeMutableBytes { c.writeSync($0.baseAddress, length: UInt16($0.count)) }
            lines.append("ch \(currentID): sent \(label) \(f.hex) -> \(String(format: "0x%08X", w))")
        }
    }

    func rfcommChannelData(_ c: IOBluetoothRFCOMMChannel!, data: UnsafeMutableRawPointer!, length: Int) {
        let bytes = Array(UnsafeRawBufferPointer(start: data, count: length))
        lines.append("ch \(currentID): RECV \(bytes.hex)")
    }

    func rfcommChannelClosed(_ c: IOBluetoothRFCOMMChannel!) {
        lines.append("ch \(currentID): closed by remote")
    }
}
