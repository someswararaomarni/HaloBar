import AppKit
import Foundation
import IOBluetooth
import Observation
import os

let logger = Logger(subsystem: "app.halobar", category: "bluetooth")

/// One RFCOMM control connection to one pair of buds.
/// Tries each of the driver's service UUIDs until the buds answer.
@Observable
final class BudsSession: NSObject, BudsTransport, IOBluetoothRFCOMMChannelDelegate {
    enum Status: Equatable {
        case connecting
        case connected
        case failed(String)
        case closed
    }

    let device: IOBluetoothDevice
    let driver: BudsDriver
    var status: Status = .connecting {
        didSet {
            guard status == .connected, oldValue != .connected else { return }
            Buds3D.flyOutPending = Date()
            // Not for buds that were already connected when HaloBar started.
            if Date().timeIntervalSince(Self.launched) > 8, !CommandLine.arguments.contains("--preview") {
                LogFile.append("Connect pop-up: buds connected")
                SoundThemes.play(.connect)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    if let self, self.status == .connected { ConnectToast.show(self) }
                }
            }
        }
    }
    var logLines: [String] = []

    @ObservationIgnored private var channel: IOBluetoothRFCOMMChannel?
    @ObservationIgnored private var channels: [BluetoothRFCOMMChannelID]?
    @ObservationIgnored private var currentChannelID: BluetoothRFCOMMChannelID = 0
    @ObservationIgnored private var refreshedSDP = false
    @ObservationIgnored private var handshakeTimer: Timer?

    init(device: IOBluetoothDevice, driver: BudsDriver) {
        self.device = device
        self.driver = driver
        super.init()
        driver.transport = self
    }

    var address: String { device.addressString ?? "" }
    /// When HaloBar started (the process's launch, not the first time this is read).
    static var launched: Date { NSRunningApplication.current.launchDate ?? .distantPast }

    func open() {
        if driver.serviceUUIDs.isEmpty && driver.preferredServiceNames.isEmpty && driver.fixedChannels.isEmpty {
            // Basic support: nothing to talk to, so the buds count as connected straight away.
            status = .connected
            log("Basic support for \(driver.modelName): no control channel")
            logServices()
            return
        }
        status = .connecting
        channels = nil
        tryNextChannel()
    }

    func close() {
        handshakeTimer?.invalidate()
        driver.stop()
        if let channel {
            channel.setDelegate(nil)
            channel.close()
        }
        channel = nil
        status = .closed
    }

    /// Writes every SDP service the buds offer (name, RFCOMM channel) to the log, for adding full support.
    func logServices() {
        let records = (device.services as? [IOBluetoothSDPServiceRecord]) ?? []
        log("SDP services (\(records.count)):")
        for r in records {
            var ch: BluetoothRFCOMMChannelID = 0
            let rf = r.getRFCOMMChannelID(&ch) == kIOReturnSuccess ? "rfcomm \(ch)" : "no rfcomm"
            var uuids: [String] = []
            if let attrs = r.attributes as? [NSNumber: IOBluetoothSDPDataElement],
               let list = attrs[1]?.getArrayValue() as? [IOBluetoothSDPDataElement] {
                uuids = list.compactMap { $0.getUUIDValue()?.description }
            }
            log("  \(r.getServiceName() ?? "(unnamed)") · \(rf) · \(uuids.joined(separator: ", "))")
        }
    }

    // MARK: Channel discovery

    private var cacheKey: String { "rfcomm.\(address)" }

    /// Candidate RFCOMM channels, best first: the one that worked last time, services the driver
    /// recognises by name, then services matching the driver's UUIDs. Firmware-update services are never used.
    private func candidateChannels() -> [BluetoothRFCOMMChannelID] {
        var out: [BluetoothRFCOMMChannelID] = []
        func add(_ ch: BluetoothRFCOMMChannelID) { if ch != 0, !out.contains(ch) { out.append(ch) } }
        let records = (device.services as? [IOBluetoothSDPServiceRecord]) ?? []
        func channel(of r: IOBluetoothSDPServiceRecord) -> BluetoothRFCOMMChannelID? {
            let name = (r.getServiceName() ?? "").uppercased()
            if name.contains("OTA") || name.contains("DFU") { return nil }
            var ch: BluetoothRFCOMMChannelID = 0
            return r.getRFCOMMChannelID(&ch) == kIOReturnSuccess ? ch : nil
        }
        if let cached = UserDefaults.standard.object(forKey: cacheKey) as? Int { add(BluetoothRFCOMMChannelID(cached)) }
        for wanted in driver.preferredServiceNames {
            for r in records where (r.getServiceName() ?? "").localizedCaseInsensitiveContains(wanted) {
                if let ch = channel(of: r) { add(ch) }
            }
        }
        for var bytes in driver.serviceUUIDs {
            let uuid = IOBluetoothSDPUUID(bytes: &bytes, length: 16)
            if let r = device.getServiceRecord(for: uuid), let ch = channel(of: r) { add(ch) }
        }
        for ch in driver.fixedChannels { add(BluetoothRFCOMMChannelID(ch)) }
        return out
    }

    private func tryNextChannel() {
        if channels == nil {
            channels = candidateChannels()
            log("Candidate channels: \(channels!.map(String.init).joined(separator: ", "))")
        }
        guard let next = channels?.first else {
            if !refreshedSDP {
                refreshedSDP = true
                channels = nil
                log("Refreshing service list (SDP)…")
                device.performSDPQuery(self)
            } else {
                status = .failed("The buds didn't answer on any control channel. Make sure they're connected to this Mac, not just paired.")
            }
            return
        }
        channels?.removeFirst()
        currentChannelID = next
        log("Opening RFCOMM channel \(next)")
        var opened: IOBluetoothRFCOMMChannel?
        let result = device.openRFCOMMChannelAsync(&opened, withChannelID: next, delegate: self)
        if result != kIOReturnSuccess {
            log(String(format: "Open failed (0x%08X)", result))
            tryNextChannel()
            return
        }
        channel = opened
        armHandshakeTimer()
    }

    private func abandonChannel(_ reason: String) {
        log(reason)
        handshakeTimer?.invalidate()
        driver.stop()
        channel?.setDelegate(nil)
        channel?.close()
        channel = nil
        tryNextChannel()
    }

    private func armHandshakeTimer() {
        handshakeTimer?.invalidate()
        handshakeTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in
            guard let self, self.status != .connected else { return }
            self.abandonChannel("No answer on channel \(self.currentChannelID), trying the next one")
        }
    }

    @objc func sdpQueryComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        tryNextChannel()
    }

    // MARK: IOBluetoothRFCOMMChannelDelegate

    func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        guard rfcommChannel === channel else { return }
        if error != kIOReturnSuccess {
            channel = nil
            handshakeTimer?.invalidate()
            log(String(format: "Channel open error 0x%08X", error))
            tryNextChannel()
            return
        }
        // Some buds report "open" twice and drop anything written after the first report,
        // so (re)start the conversation on every report until they answer.
        guard status != .connected else { return }
        log("Channel \(currentChannelID) open, saying hello")
        driver.stop()
        driver.start()
        armHandshakeTimer()
    }

    func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
        guard rfcommChannel === channel, let dataPointer else { return }
        let bytes = Array(UnsafeRawBufferPointer(start: dataPointer, count: dataLength))
        driver.receive(bytes)
    }

    func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        guard rfcommChannel === channel else { return }
        channel = nil
        if status == .connected {
            log("Channel closed")
            status = .closed
        } else {
            handshakeTimer?.invalidate()
            log("Channel \(currentChannelID) closed before answering")
            tryNextChannel()
        }
    }

    // MARK: BudsTransport

    func write(_ bytes: [UInt8]) {
        guard let channel else { return }
        var copy = bytes
        let result = copy.withUnsafeMutableBytes { buf in
            channel.writeSync(buf.baseAddress, length: UInt16(buf.count))
        }
        if result != kIOReturnSuccess { log(String(format: "Write failed 0x%08X", result)) }
    }

    func handshakeSucceeded() {
        handshakeTimer?.invalidate()
        status = .connected
        UserDefaults.standard.set(Int(currentChannelID), forKey: cacheKey)
        log("Connected to \(driver.modelName) on channel \(currentChannelID)")
    }

    func log(_ message: String) {
        logger.notice("\(message, privacy: .public)")
        LogFile.append(message)
        let stamp = Date.now.formatted(.dateTime.hour().minute().second())
        logLines.append("\(stamp)  \(message)")
        if logLines.count > 300 { logLines.removeFirst(logLines.count - 300) }
    }
}

/// Plain-text log at ~/Library/Logs/HaloBar.log (trimmed to ~500 KB) so diagnostics survive restarts.
enum LogFile {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/HaloBar.log")
    static func append(_ message: String) {
        let line = "\(Date.now.ISO8601Format())  \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            if (try? h.seekToEnd()) ?? 0 > 500_000 { try? h.truncate(atOffset: 0) }
            try? h.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
