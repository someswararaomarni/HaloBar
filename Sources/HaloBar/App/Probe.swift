import Foundation
import IOBluetooth

/// `HaloBar --probe <file>`: writes every SDP service (name, UUIDs, RFCOMM channel) of the paired buds to a file.
enum Probe {
    private static var linkProbe: LinkProbe?
    static func runIfRequested() {
        let args = CommandLine.arguments
        if let j = args.firstIndex(of: "--audio-probe"), args.count > j + 1 {
            let apps = AudioActivity.playingApps()
            try? "supported=\(AudioActivity.supported) playing=\(apps)".write(toFile: args[j + 1], atomically: true, encoding: .utf8)
            exit(0)
        }
        // --probe-list <file>: every paired device as HaloBar sees it, without contacting any of them.
        if let j = args.firstIndex(of: "--probe-list"), args.count > j + 1 {
            func rows(_ list: [IOBluetoothDevice]) -> [String] {
                list.map { d in
                    let driver = DeviceManager.driver(for: d)?.modelName ?? "-"
                    let services = (d.services as? [IOBluetoothSDPServiceRecord])?.count ?? 0
                    return "  \(d.name ?? "(no name)") \(d.addressString ?? "?") connected=\(d.isConnected()) handle=\(d.connectionHandle) paired=\(d.isPaired()) driver=\(driver) services=\(services)"
                }
            }
            let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
            var out = ["pairedDevices:"] + rows(paired)
            out += ["looked up by address:"] + rows(Set(paired.compactMap(\.addressString)).sorted().compactMap { IOBluetoothDevice(addressString: $0) })
            try? out.joined(separator: "\n").write(toFile: args[j + 1], atomically: true, encoding: .utf8)
            exit(0)
        }
        // --probe-link <file> <name> <channel>: can the control channel be opened even if macOS says "not connected"?
        if let j = args.firstIndex(of: "--probe-link"), args.count > j + 3, let ch = UInt8(args[j + 3]) {
            linkProbe = LinkProbe(file: args[j + 1], name: args[j + 2].lowercased(), channel: ch)
            linkProbe?.start()
            return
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

/// Opens the baseband link and one RFCOMM channel without trusting `isConnected()`, sends nothing, and reports each step.
final class LinkProbe: NSObject, IOBluetoothRFCOMMChannelDelegate {
    private let file: String, name: String, channel: BluetoothRFCOMMChannelID
    private var lines: [String] = []
    private var rfcomm: IOBluetoothRFCOMMChannel?
    private var device: IOBluetoothDevice?
    private let began = Date()

    init(file: String, name: String, channel: BluetoothRFCOMMChannelID) {
        self.file = file; self.name = name; self.channel = channel
    }

    private func note(_ s: String) {
        lines.append(String(format: "%5.1fs  ", Date().timeIntervalSince(began)) + s + " connected=\(device?.isConnected() ?? false)")
    }

    func start() {
        device = ((IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []).first { ($0.name ?? "").lowercased().contains(name) }
        guard let device else { lines.append("not paired"); finish(); return }
        note("start")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [self] in
            note("after 5 s")
            note("openConnection -> \(device.openConnection(self))")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [self] in
            note("before RFCOMM")
            let r = device.openRFCOMMChannelAsync(&rfcomm, withChannelID: channel, delegate: self)
            note("openRFCOMM \(channel) -> \(r)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [self] in note("timeout"); finish() }
    }

    @objc func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) { note("connectionComplete \(status)") }

    func rfcommChannelOpenComplete(_ c: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        note("RFCOMM open complete \(status)")
        _ = c?.close()
        finish()
    }

    private func finish() {
        try? lines.joined(separator: "\n").write(toFile: file, atomically: true, encoding: .utf8)
        exit(0)
    }
}
