import CoreAudio
import Foundation
import IOBluetooth

/// Reports which apps on this Mac are currently sending audio out, using CoreAudio's
/// process objects (public API, macOS 14.2+). No audio is captured; only the "is playing" flag is read.
enum AudioActivity {
    static var supported: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    /// Bundle IDs (or "pid N") of processes with an active output stream, excluding HaloBar itself.
    static func playingApps() -> [String] {
        guard #available(macOS 14.2, *) else { return [] }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }

        let me = getpid()
        var out: [String] = []
        for id in ids {
            var running: UInt32 = 0
            var rs = UInt32(MemoryLayout<UInt32>.size)
            var ra = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningOutput,
                                                mScope: kAudioObjectPropertyScopeGlobal,
                                                mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(id, &ra, 0, nil, &rs, &running) == noErr, running != 0 else { continue }

            var pid: pid_t = 0
            var ps = UInt32(MemoryLayout<pid_t>.size)
            var pa = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID,
                                                mScope: kAudioObjectPropertyScopeGlobal,
                                                mElement: kAudioObjectPropertyElementMain)
            _ = AudioObjectGetPropertyData(id, &pa, 0, nil, &ps, &pid)
            if pid == me { continue }

            var bundle: Unmanaged<CFString>?
            var bs = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var ba = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID,
                                                mScope: kAudioObjectPropertyScopeGlobal,
                                                mElement: kAudioObjectPropertyElementMain)
            let name: String
            if AudioObjectGetPropertyData(id, &ba, 0, nil, &bs, &bundle) == noErr, let b = bundle?.takeRetainedValue() as String?, !b.isEmpty {
                name = b
            } else {
                name = "pid \(pid)"
            }
            out.append(name)
        }
        return out
    }
}

/// Remembers buds sent to the phone, so Auto Switch doesn't pull them back.
/// Ends when the user connects them here, or when they turn up connected here again after having left.
struct PhoneHold: Equatable {
    private(set) var id: String?
    private var left = false

    /// `left` is true when restoring after a relaunch: the buds went away before that.
    init(id: String? = nil) { self.id = id; left = id != nil }

    mutating func hold(_ buds: String) { id = buds; left = false }
    mutating func release(_ buds: String) { if id == buds { id = nil } }

    /// Whether Auto Switch must leave these buds alone right now.
    mutating func blocks(_ buds: String, isConnected: Bool) -> Bool {
        guard id == buds else { return false }
        if !isConnected { left = true } else if left { id = nil; return false }
        return true
    }
}

/// "Auto switch to Mac": when an app starts playing sound on this Mac, connect the buds here;
/// after the Mac has been quiet for a while, let them go so the phone can take them back.
///
/// This is HaloBar's own switching. Samsung's Auto Switch only runs between Galaxy devices
/// signed in to one Samsung account and can't include a Mac.
final class AutoSwitcher {
    enum Release: Int, CaseIterable, Identifiable {
        case never = 0, twoMinutes = 120, fiveMinutes = 300, tenMinutes = 600
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .never: "Never"
            case .twoMinutes: "2 min"
            case .fiveMinutes: "5 min"
            case .tenMinutes: "10 min"
            }
        }
    }

    private weak var manager: DeviceManager?
    private var timer: Timer?
    private var wasPlaying = false
    private var quietSince: Date?
    /// Set when we connected the buds because of Mac audio; only those connections are released when idle.
    private(set) var connectedByUs: String?
    /// The user disconnected while audio was playing; don't grab the buds back until the Mac goes quiet.
    private var suppressed = false
    private var phoneHold = PhoneHold(id: UserDefaults.standard.string(forKey: "sentToPhone")) {
        didSet { if phoneHold.id != oldValue.id { UserDefaults.standard.set(phoneHold.id, forKey: "sentToPhone") } }
    }

    static var enabled: Bool { UserDefaults.standard.bool(forKey: "autoSwitch") }
    static var release: Release {
        Release(rawValue: UserDefaults.standard.object(forKey: "autoRelease") as? Int ?? Release.fiveMinutes.rawValue) ?? .fiveMinutes
    }

    init(manager: DeviceManager) {
        self.manager = manager
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
    }

    func userDisconnected() {
        if wasPlaying { suppressed = true }
        connectedByUs = nil
    }

    func sentToPhone(_ id: String) {
        phoneHold.hold(id)
        connectedByUs = nil
    }

    /// The user asked for these buds on this Mac again.
    func userConnected(_ id: String) { phoneHold.release(id) }

    private func tick() {
        guard Self.enabled, AudioActivity.supported, let manager else { return }
        let apps = AudioActivity.playingApps()
        let playing = !apps.isEmpty
        defer { wasPlaying = playing }

        guard let target = manager.autoSwitchTarget else { return }
        let held = phoneHold.blocks(target.id, isConnected: target.isConnected)

        if playing {
            quietSince = nil
            if !wasPlaying { LogFile.append("Auto switch: audio started (\(apps.joined(separator: ", ")))") }
            if !target.isConnected, !suppressed, !held, manager.connectingID == nil {
                LogFile.append("Auto switch: connecting \(target.name) to this Mac")
                connectedByUs = target.id
                manager.connect(target, byUser: false)
            }
        } else {
            suppressed = false
            if wasPlaying { quietSince = .now }
            let release = Self.release
            if release != .never, connectedByUs == target.id, target.isConnected,
               let since = quietSince, Date.now.timeIntervalSince(since) >= TimeInterval(release.rawValue) {
                LogFile.append("Auto switch: Mac quiet for \(release.title), handing \(target.name) back")
                connectedByUs = nil
                quietSince = nil
                manager.disconnect(target, byUser: false)
            }
        }
    }
}
