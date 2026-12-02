import Foundation
import IOBluetooth
import Observation
import os

let logger = Logger(subsystem: "app.budsbar", category: "bluetooth")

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
    var status: Status = .connecting
    var logLines: [String] = []

    @ObservationIgnored private var channel: IOBluetoothRFCOMMChannel?
    @ObservationIgnored private var candidate = 0
    @ObservationIgnored private var refreshedSDP = false
    @ObservationIgnored private var handshakeTimer: Timer?

    init(device: IOBluetoothDevice, driver: BudsDriver) {
        self.device = device
        self.driver = driver
        super.init()
        driver.transport = self
    }

    var address: String { device.addressString ?? "" }

    func open() {
        status = .connecting
        candidate = 0
        tryNextService()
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

    // MARK: Channel discovery

    private func tryNextService() {
        let uuids = driver.serviceUUIDs
        guard candidate < uuids.count else {
            if !refreshedSDP {
                refreshedSDP = true
                candidate = 0
                log("Refreshing service list (SDP)…")
                device.performSDPQuery(self)
            } else {
                status = .failed("The buds didn't open a control channel. Make sure they're connected to this Mac.")
            }
            return
        }
        var bytes = uuids[candidate]
        candidate += 1
        let uuid = IOBluetoothSDPUUID(bytes: &bytes, length: 16)
        guard let record = device.getServiceRecord(for: uuid) else {
            log("Service \(Array(bytes.prefix(4)).hex)… not offered")
            tryNextService()
            return
        }
        var channelID: BluetoothRFCOMMChannelID = 0
        guard record.getRFCOMMChannelID(&channelID) == kIOReturnSuccess else {
            log("Service \(Array(bytes.prefix(4)).hex)… has no RFCOMM channel")
            tryNextService()
            return
        }
        log("Opening RFCOMM channel \(channelID)")
        var opened: IOBluetoothRFCOMMChannel?
        let result = device.openRFCOMMChannelAsync(&opened, withChannelID: channelID, delegate: self)
        if result != kIOReturnSuccess {
            log(String(format: "Open failed (0x%08X)", result))
            tryNextService()
            return
        }
        channel = opened
    }

    @objc func sdpQueryComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        tryNextService()
    }

    // MARK: IOBluetoothRFCOMMChannelDelegate

    func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        guard rfcommChannel === channel else { return }
        if error != kIOReturnSuccess {
            log(String(format: "Channel open error 0x%08X", error))
            channel = nil
            tryNextService()
            return
        }
        log("Channel open, saying hello")
        driver.start()
        handshakeTimer?.invalidate()
        handshakeTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in
            guard let self, self.status != .connected else { return }
            self.log("No answer on this channel, trying the next one")
            self.driver.stop()
            self.channel?.setDelegate(nil)
            self.channel?.close()
            self.channel = nil
            self.tryNextService()
        }
    }

    func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
        guard rfcommChannel === channel, let dataPointer else { return }
        let bytes = Array(UnsafeRawBufferPointer(start: dataPointer, count: dataLength))
        driver.receive(bytes)
    }

    func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        guard rfcommChannel === channel else { return }
        log("Channel closed")
        channel = nil
        if status == .connected { status = .closed }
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
        log("Connected to \(driver.modelName)")
    }

    func log(_ message: String) {
        logger.debug("\(message, privacy: .public)")
        let stamp = Date.now.formatted(.dateTime.hour().minute().second())
        logLines.append("\(stamp)  \(message)")
        if logLines.count > 300 { logLines.removeFirst(logLines.count - 300) }
    }
}
