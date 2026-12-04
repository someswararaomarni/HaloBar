import CoreAudio
import Foundation

/// Which microphone macOS uses while buds are connected. macOS switches the input to the buds on
/// connect, which drops their playback to low-quality call audio; by default HaloBar moves it back
/// to the Mac's own mic. Choosing Earbuds keeps (or puts) the input on the buds.
final class MicRouter: ObservableObject {
    enum Choice: String, CaseIterable { case mac, earbuds }

    static let shared = MicRouter()
    static let key = "micChoice"

    @Published var choice: Choice {
        didSet { UserDefaults.standard.set(choice.rawValue, forKey: Self.key); apply() }
    }

    private var started = false

    private init() {
        choice = Choice(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .mac
    }

    /// Watches the default input and the device list, so it reacts when buds connect or macOS switches.
    func start() {
        guard !started else { return }
        started = true
        for selector in [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDevices] {
            var addr = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
                // macOS settles the new device over a moment; apply after it does.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.apply() }
            }
        }
        apply()
    }

    func apply() {
        let inputs = Self.inputDevices()
        guard let current = Self.defaultInput() else { return }
        switch choice {
        case .mac:
            guard Self.transport(current) == kAudioDeviceTransportTypeBluetooth,
                  let mac = inputs.first(where: { Self.transport($0) == kAudioDeviceTransportTypeBuiltIn }) else { return }
            Self.setDefaultInput(mac)
            NSLog("HaloBar Mic: moved input back to the Mac's microphone")
        case .earbuds:
            guard Self.transport(current) != kAudioDeviceTransportTypeBluetooth,
                  let buds = inputs.first(where: { Self.transport($0) == kAudioDeviceTransportTypeBluetooth }) else { return }
            Self.setDefaultInput(buds)
            NSLog("HaloBar Mic: using the earbuds' microphone")
        }
    }

    // MARK: CoreAudio helpers

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func defaultInput() -> AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDefaultInputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr,
              id != 0 else { return nil }
        return id
    }

    static func setDefaultInput(_ id: AudioDeviceID) {
        var addr = address(kAudioHardwarePropertyDefaultInputDevice)
        var dev = id
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil,
                                   UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
    }

    static func transport(_ id: AudioDeviceID) -> UInt32 {
        var addr = address(kAudioDevicePropertyTransportType)
        var t = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &t)
        return t
    }

    static func inputDevices() -> [AudioDeviceID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { id in
            var a = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput)
            var s = UInt32(0)
            return AudioObjectGetPropertyDataSize(id, &a, 0, nil, &s) == noErr && s > 0
        }
    }
}
