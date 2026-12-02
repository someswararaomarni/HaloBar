import Foundation
import IOBluetooth

/// `HaloBar --probe <file>`: writes every SDP service (name, UUIDs, RFCOMM channel) of the paired buds to a file.
enum Probe {
    static func runIfRequested() {
        let args = CommandLine.arguments
        if let j = args.firstIndex(of: "--audio-probe"), args.count > j + 1 {
            let apps = AudioActivity.playingApps()
            try? "supported=\(AudioActivity.supported) playing=\(apps)".write(toFile: args[j + 1], atomically: true, encoding: .utf8)
            exit(0)
        }
        guard let i = args.firstIndex(of: "--probe"), args.count > i + 1 else { return }
        let out = args[i + 1]
        var lines: [String] = []
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        // Optional name filter after the file, e.g. --probe out.txt JBL, to inspect buds HaloBar doesn't support yet.
        let filter = args.count > i + 2 ? args[i + 2].lowercased() : nil
        let targets = paired.filter { d in
            if let filter { return (d.name ?? "").lowercased().contains(filter) }
            return DeviceManager.driver(for: d) != nil
        }
        var pending = targets.count
        func finish() {
            try? lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
            exit(0)
        }
        if targets.isEmpty { lines.append("no supported devices"); finish() }
        let helper = SDPHelper()
        for d in targets {
            helper.query(d) { status in
                lines.append("== \(d.name ?? "?") \(d.addressString ?? "") connected=\(d.isConnected()) sdpStatus=\(status)")
                for rec in (d.services as? [IOBluetoothSDPServiceRecord]) ?? [] {
                    var ch: BluetoothRFCOMMChannelID = 0
                    let hasCh = rec.getRFCOMMChannelID(&ch) == kIOReturnSuccess
                    var uuids: [String] = []
                    if let list = rec.getAttributeDataElement(1)?.getArrayValue() as? [IOBluetoothSDPDataElement] {
                        for e in list { if let u = e.getUUIDValue() { uuids.append(u.description) } }
                    }
                    lines.append("  \(rec.getServiceName() ?? "(no name)")  rfcomm=\(hasCh ? String(ch) : "-")  classes=\(uuids.joined(separator: ","))")
                }
                pending -= 1
                if pending == 0 { finish() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { lines.append("timeout"); finish() }
    }
}

final class SDPHelper: NSObject {
    private var callbacks: [String: (IOReturn) -> Void] = [:]
    func query(_ d: IOBluetoothDevice, _ done: @escaping (IOReturn) -> Void) {
        callbacks[d.addressString ?? ""] = done
        if d.performSDPQuery(self) != kIOReturnSuccess { done(-1) }
    }
    @objc func sdpQueryComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        callbacks.removeValue(forKey: device.addressString ?? "")?(status)
    }
}
