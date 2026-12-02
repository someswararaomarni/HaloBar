import Foundation

/// The link a driver talks through (an RFCOMM channel in the app, a fake in tests).
protocol BudsTransport: AnyObject {
    func write(_ bytes: [UInt8])
    func log(_ message: String)
    /// Called once the buds answer with a valid packet, so the session knows this channel is the right one.
    func handshakeSucceeded()
}

enum BudsToggle {
    case gameMode, detectConversations, sidetone, seamlessConnection, outsideDoubleTap, hiResAudio, multipoint
    case volumeLimit, autoPowerOff
}

/// One implementation per wire protocol. All calls happen on the main thread.
protocol BudsDriver: AnyObject {
    var family: BudsFamily { get }
    var modelName: String { get }
    var capabilities: Capabilities { get }
    /// RFCOMM service UUIDs to try, in order (each is a 16-byte UUID).
    var serviceUUIDs: [[UInt8]] { get }
    /// SDP service names that identify the control channel (matched case-insensitively), tried before the UUIDs.
    var preferredServiceNames: [String] { get }
    /// RFCOMM channels to try when the buds don't advertise a usable service (e.g. Huawei uses 16).
    var fixedChannels: [UInt8] { get }
    var state: BudsState { get }
    var transport: BudsTransport? { get set }

    func start()
    func stop()
    func receive(_ bytes: [UInt8])
    /// Ask the buds to re-report their state (called when the popover opens).
    func refresh()

    func setNoiseMode(_ mode: NoiseMode)
    func setAncLevel(_ level: Int)
    func setAmbientVolume(_ value: Int)
    func setEqualizer(_ preset: Int)
    func setGesture(_ key: GestureKey, action: Int)
    func setTouchLock(_ locked: Bool)
    func setFindBuds(_ on: Bool)
    func setMute(_ side: Side, muted: Bool)
    func setToggle(_ toggle: BudsToggle, _ on: Bool)
    func setConversationDuration(_ index: Int)
}

extension BudsDriver {
    func stop() {}
    func refresh() {}
    var preferredServiceNames: [String] { [] }
    var fixedChannels: [UInt8] { [] }
    func setAncLevel(_ level: Int) {}
    func setAmbientVolume(_ value: Int) {}
    func setEqualizer(_ preset: Int) {}
    func setTouchLock(_ locked: Bool) {}
    func setMute(_ side: Side, muted: Bool) {}
    func setConversationDuration(_ index: Int) {}
}

enum UUIDBytes {
    /// Parses "xxxxxxxx-xxxx-..." into 16 big-endian bytes.
    static func from(_ string: String) -> [UInt8] {
        let hex = string.replacingOccurrences(of: "-", with: "")
        var out: [UInt8] = []
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2)
            out.append(UInt8(hex[idx..<next], radix: 16) ?? 0)
            idx = next
        }
        return out
    }

    static let serialPort = from("00001101-0000-1000-8000-00805f9b34fb")
}

extension Array where Element == UInt8 {
    var hex: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}
