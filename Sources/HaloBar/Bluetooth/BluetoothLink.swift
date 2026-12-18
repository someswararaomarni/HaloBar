import CoreAudio
import Foundation
import IOBluetooth

/// Whether buds are connected to this Mac.
///
/// On macOS 27.3 `IOBluetoothDevice.isConnected()` was seen staying false, with no connect notification,
/// for buds that were connected and playing (their control channel still opened normally). So a live
/// Bluetooth audio device with the buds' address counts as connected too.
enum BluetoothLink {
    static func isConnected(_ device: IOBluetoothDevice) -> Bool {
        if device.isConnected() { return true }
        guard let address = device.addressString else { return false }
        return audioUIDs().contains { matches(uid: $0, address: address) }
    }

    /// CoreAudio names Bluetooth devices by address, e.g. "FC-6E-83-4B-21-57:output".
    static func matches(uid: String, address: String) -> Bool {
        func hex(_ s: String) -> String { s.lowercased().filter(\.isHexDigit) }
        let want = hex(address)
        return want.count == 12 && hex(String(uid.prefix(17))) == want
    }

    /// Calls `changed` on the main queue whenever an audio device appears or goes away.
    static func onAudioDevicesChanged(_ changed: @escaping () -> Void) {
        var addr = property(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { _, _ in changed() }
    }

    private static func property(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func audioUIDs() -> [String] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var addr = property(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var transport: UInt32 = 0
            var ts = UInt32(MemoryLayout<UInt32>.size)
            var ta = property(kAudioDevicePropertyTransportType)
            guard AudioObjectGetPropertyData(id, &ta, 0, nil, &ts, &transport) == noErr,
                  transport == kAudioDeviceTransportTypeBluetooth else { return nil }
            var uid: Unmanaged<CFString>?
            var us = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var ua = property(kAudioDevicePropertyDeviceUID)
            guard AudioObjectGetPropertyData(id, &ua, 0, nil, &us, &uid) == noErr else { return nil }
            return uid?.takeRetainedValue() as String?
        }
    }
}
