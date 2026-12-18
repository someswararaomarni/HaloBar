import Foundation

/// Galaxy Buds2 and newer (Buds2 Pro, Buds3, Buds3 Pro, Buds FE, Buds4, Buds4 Pro).
///
/// Frame: FD | size(LE16, low 10 bits) | msgId | payload | CRC16-XMODEM(msgId+payload, LE) | DD
/// where size = 1 + payload + 2.
final class SamsungDriver: BudsDriver {
    enum Model: String {
        case buds2 = "Galaxy Buds2"
        case buds2Pro = "Galaxy Buds2 Pro"
        case budsFE = "Galaxy Buds FE"
        case buds3 = "Galaxy Buds3"
        case buds3FE = "Galaxy Buds3 FE"
        case buds3Pro = "Galaxy Buds3 Pro"
        case buds4 = "Galaxy Buds4"
        case buds4Pro = "Galaxy Buds4 Pro"

        private static let otherBrands = [
            "oneplus", "realme", "oppo", "redmi", "xiaomi", "pixel",
            "noise", "nothing", "cmf", "huawei", "honor", "sony",
            "jbl", "soundcore", "anker", "airpods", "beats",
        ]

        static func detect(_ name: String) -> Model? {
            let lower = name.lowercased()
            let n = lower.replacingOccurrences(of: " ", with: "")
            // Samsung phones often drop "Galaxy " in personalized names (e.g. "Alex's Buds4 Pro").
            let hasSamsungToken = n.contains("galaxybuds")
                || (!otherBrands.contains(where: lower.contains)
                    && (lower.contains("buds4") || lower.contains("buds3")
                        || lower.contains("buds2") || lower.contains("budsfe")
                        || lower.contains("buds fe")))
            guard hasSamsungToken else { return nil }
            if n.contains("buds4pro") { return .buds4Pro }
            if n.contains("buds4") { return .buds4 }
            if n.contains("buds3pro") { return .buds3Pro }
            if n.contains("buds3fe") { return .buds3FE }
            if n.contains("buds3") { return .buds3 }
            if n.contains("buds2pro") { return .buds2Pro }
            if n.contains("budsfe") { return .budsFE }
            if n.contains("buds2") { return .buds2 }
            return nil
        }

        var isPro: Bool { [.buds2Pro, .buds3Pro, .buds4Pro].contains(self) }
        var isGen4: Bool { self == .buds4 || self == .buds4Pro }
    }

    enum Msg: UInt8 {
        case statusUpdated = 0x60
        case extendedStatusUpdated = 0x61
        case noiseControlsUpdate = 0x77
        case noiseControls = 0x78
        case detectConversations = 0x7A
        case detectConversationsDuration = 0x7B
        case ambientModeUpdated = 0x81
        case noiseReductionLevel = 0x83
        case ambientVolume = 0x84
        case adjustSoundSync = 0x85   // "Game mode" / low latency
        case equalizer = 0x86
        case managerInfo = 0x88
        case sidetone = 0x8B
        case lockTouchpad = 0x90
        case setTouchpadOption = 0x92
        case outsideDoubleTap = 0x95
        case findStart = 0xA0
        case findStop = 0xA1
        case muteEarbud = 0xA2
        case muteStatusUpdated = 0xA3
        case seamlessConnection = 0xAF
    }

    let model: Model
    let state = BudsState()
    weak var transport: BudsTransport?
    private var buffer: [UInt8] = []
    private var handshakeDone = false

    init(model: Model) { self.model = model }

    var family: BudsFamily { .samsung }
    var modelName: String { model.rawValue }
    var preferredServiceNames: [String] { ["GEARMANAGER", "SAMSUNGDEVICE"] }
    var serviceUUIDs: [[UInt8]] {
        [UUIDBytes.from("2e73a4ad-332d-41fc-90e2-16bef06523f2"), UUIDBytes.serialPort]
    }

    /// Per-model feature table, taken from GalaxyBudsClient's device specifications
    /// (Model/Specifications/*DeviceSpec.cs). Models are listed explicitly so nothing is shown that the buds lack.
    var capabilities: Capabilities {
        let m = model
        var c = Capabilities()

        // Noise control: every supported model has Off / ANC / Ambient; only the Buds4 generation adds Adaptive.
        c.noiseModes = [.off, .anc, .ambient]
        if m == .buds4 || m == .buds4Pro { c.noiseModes.append(.adaptive) }
        // ANC strength (AncNoiseReductionLevels): FE models only.
        if m == .budsFE || m == .buds3FE {
            c.ancLevels = [Choice(id: 0, title: "Low"), Choice(id: 1, title: "High")]
        }
        // Ambient volume slider (AmbientSoundVolume): Buds2, Buds3, Buds4 (max 2) and Buds4 Pro (max 4).
        switch m {
        case .buds2, .buds3, .buds4: c.ambientVolumeMax = 2
        case .buds4Pro: c.ambientVolumeMax = 4
        default: c.ambientVolumeMax = 0
        }

        // Equalizer presets: every model.
        c.eqPresets = [
            Choice(id: 0, title: "Normal", symbol: "slider.horizontal.3"),
            Choice(id: 1, title: "Bass Boost", symbol: "speaker.wave.3"),
            Choice(id: 2, title: "Soft", symbol: "cloud"),
            Choice(id: 3, title: "Dynamic", symbol: "bolt"),
            Choice(id: 4, title: "Clear", symbol: "drop"),
            Choice(id: 5, title: "Treble Boost", symbol: "arrow.up.right"),
        ]

        // Touch & hold action (StandardTouchMap): every model.
        c.gestures = [.hold]
        c.gestureActions = [
            Choice(id: 1, title: "Voice assistant"),
            Choice(id: 2, title: "Noise controls"),
            Choice(id: 3, title: "Volume"),
            Choice(id: 4, title: "Spotify"),
        ]
        // Touch lock (TouchpadLock): not on the Buds4 generation.
        c.touchLock = !(m == .buds4 || m == .buds4Pro)
        // Double-tap earbud edge for volume (DoubleTapVolume): all but Buds4 Pro.
        c.outsideDoubleTap = m != .buds4Pro

        // Low-latency game mode (AdjustSoundSync): not on the FE models.
        c.gameMode = !(m == .budsFE || m == .buds3FE)
        // Voice detect (DetectConversations): Pro models only.
        c.detectConversations = m == .buds2Pro || m == .buds3Pro || m == .buds4Pro
        // Ambient sound during calls (AmbientSidetone), seamless switching, find my earbuds: every model.
        c.sidetone = true
        c.seamlessConnection = true
        c.findBuds = true
        c.muteWhileFinding = true
        return c
    }

    // MARK: Framing

    static func crc16(_ data: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0
        for byte in data {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1
            }
        }
        return crc
    }

    static func encode(_ id: UInt8, _ payload: [UInt8]) -> [UInt8] {
        let size = 1 + payload.count + 2
        let crc = crc16([id] + payload)
        return [0xFD, UInt8(size & 0xFF), UInt8((size >> 8) & 0x03), id]
            + payload
            + [UInt8(crc & 0xFF), UInt8(crc >> 8), 0xDD]
    }

    /// Pulls every complete frame out of `buffer`, leaving any partial frame behind.
    static func decode(_ buffer: inout [UInt8]) -> [(id: UInt8, payload: [UInt8])] {
        var out: [(UInt8, [UInt8])] = []
        while true {
            guard let start = buffer.firstIndex(of: 0xFD) else { buffer.removeAll(); break }
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 3 else { break }
            let size = (Int(buffer[1]) | Int(buffer[2]) << 8) & 0x3FF
            let total = size + 4
            guard size >= 3 else { buffer.removeFirst(); continue }
            guard buffer.count >= total else { break }
            guard buffer[total - 1] == 0xDD else { buffer.removeFirst(); continue }
            let id = buffer[3]
            let payload = Array(buffer[4..<(4 + size - 3)])
            let crcLo = buffer[total - 3], crcHi = buffer[total - 2]
            let ok = crc16([id] + payload) == (UInt16(crcHi) << 8 | UInt16(crcLo))
            buffer.removeFirst(total)
            if ok { out.append((id, payload)) }
        }
        return out
    }

    private func send(_ msg: Msg, _ payload: [UInt8] = []) {
        let frame = Self.encode(msg.rawValue, payload)
        transport?.log("→ \(msg) \(payload.hex)")
        transport?.write(frame)
    }

    // MARK: Lifecycle

    func start() {
        // Tell the buds a manager app is attached: [version 1, client type 2 = non-Samsung, SDK 34].
        send(.managerInfo, [0x01, 0x02, 0x22])
    }

    func receive(_ bytes: [UInt8]) {
        buffer += bytes
        for (id, payload) in Self.decode(&buffer) {
            if !handshakeDone { handshakeDone = true; transport?.handshakeSucceeded() }
            handle(id, payload)
        }
    }

    private func wear(_ nibble: UInt8) -> WearState {
        switch nibble {
        case 1: .wearing
        case 2: .outOfEar
        case 3, 4: .inCase
        default: .unknown
        }
    }

    private func battery(_ b: UInt8) -> Int? { b <= 100 && b > 0 ? Int(b) : nil }

    func handle(_ id: UInt8, _ p: [UInt8]) {
        let name = Msg(rawValue: id).map { "\($0)" } ?? String(format: "0x%02X", id)
        transport?.log("← \(name) \(p.hex)")
        let s = state
        switch Msg(rawValue: id) {
        case .statusUpdated where p.count >= 7:
            s.batteryLeft = battery(p[1]) ?? s.batteryLeft
            s.batteryRight = battery(p[2]) ?? s.batteryRight
            s.wearLeft = wear(p[5] >> 4)
            s.wearRight = wear(p[5] & 0x0F)
            s.batteryCase = battery(p[6])
            if p.count >= 8 { applyCharging(p[7]) }

        case .extendedStatusUpdated where p.count >= 13:
            s.batteryLeft = battery(p[2]) ?? s.batteryLeft
            s.batteryRight = battery(p[3]) ?? s.batteryRight
            s.wearLeft = wear(p[6] >> 4)
            s.wearRight = wear(p[6] & 0x0F)
            s.batteryCase = battery(p[7])
            s.gameMode = p[8] == 1
            s.eqPreset = Int(min(p[9], 5))
            s.touchLocked = (p[10] & 0x80) == 0
            s.gestureActions[GestureKey(side: .left, gesture: .hold)] = Int(p[11] >> 4)
            s.gestureActions[GestureKey(side: .right, gesture: .hold)] = Int(p[11] & 0x0F)
            s.noiseMode = noiseMode(p[12])
            if p.count > 19 { s.seamlessConnection = p[19] == 0 }
            if p.count > 24 {
                s.ambientVolume = Int(p[23])
                s.ancLevel = Int(min(p[24], 1))
            }
            if p.count > 27 {
                s.detectConversations = p[26] == 1
                s.detectConversationsDuration = Int(p[27] > 2 ? 1 : p[27])
            }
            if p.count > 33 {
                s.outsideDoubleTap = p[32] == 1
                s.sidetone = p[33] == 1
            }
            let chargingIndex = model == .buds2Pro ? 43 : 42
            if p.count > chargingIndex, !model.isGen4 { applyCharging(p[chargingIndex]) }

        case .noiseControlsUpdate where p.count >= 1:
            s.noiseMode = noiseMode(p[0])

        case .ambientModeUpdated where p.count >= 1:
            if p[0] == 1 { s.noiseMode = .ambient } else if s.noiseMode == .ambient { s.noiseMode = .off }

        case .muteStatusUpdated where p.count >= 2:
            s.mutedLeft = p[0] == 1
            s.mutedRight = p[1] == 1

        default:
            break
        }
    }

    private func applyCharging(_ bits: UInt8) {
        state.chargingLeft = bits & 0x10 != 0
        state.chargingRight = bits & 0x04 != 0
        state.chargingCase = bits & 0x01 != 0
    }

    private func noiseMode(_ b: UInt8) -> NoiseMode? {
        switch b {
        case 0: .off
        case 1: .anc
        case 2: .ambient
        case 3: .adaptive
        default: nil
        }
    }

    // MARK: Commands

    func setNoiseMode(_ mode: NoiseMode) {
        let v: UInt8 = switch mode { case .off: 0; case .anc: 1; case .ambient: 2; case .adaptive: 3 }
        state.noiseMode = mode
        send(.noiseControls, [v])
    }

    func setAncLevel(_ level: Int) {
        state.ancLevel = level
        send(.noiseReductionLevel, [UInt8(level)])
    }

    func setAmbientVolume(_ value: Int) {
        state.ambientVolume = value
        send(.ambientVolume, [UInt8(value)])
    }

    func setEqualizer(_ preset: Int) {
        state.eqPreset = preset
        send(.equalizer, [UInt8(preset)])
    }

    func setGesture(_ key: GestureKey, action: Int) {
        state.gestureActions[key] = action
        let l = state.gestureActions[GestureKey(side: .left, gesture: .hold)] ?? 2
        let r = state.gestureActions[GestureKey(side: .right, gesture: .hold)] ?? 2
        send(.setTouchpadOption, [UInt8(l), UInt8(r)])
    }

    func setTouchLock(_ locked: Bool) {
        state.touchLocked = locked
        let unlocked: UInt8 = locked ? 0 : 1
        // Every model with touch lock has AdvancedTouchLock: [!lockAll, tap, double, triple, hold, double-on-call, hold-on-call].
        send(.lockTouchpad, [unlocked, 1, 1, 1, 1, 1, 1])
    }

    func setFindBuds(_ on: Bool) {
        state.findingBuds = on
        send(on ? .findStart : .findStop)
        if !on {
            state.mutedLeft = false
            state.mutedRight = false
        }
    }

    func setMute(_ side: Side, muted: Bool) {
        if side == .left { state.mutedLeft = muted } else { state.mutedRight = muted }
        send(.muteEarbud, [state.mutedLeft ? 1 : 0, state.mutedRight ? 1 : 0])
    }

    func setConversationDuration(_ index: Int) {
        state.detectConversationsDuration = index
        send(.detectConversationsDuration, [UInt8(index)])
    }

    func setToggle(_ toggle: BudsToggle, _ on: Bool) {
        let b: UInt8 = on ? 1 : 0
        switch toggle {
        case .gameMode: state.gameMode = on; send(.adjustSoundSync, [b])
        case .detectConversations: state.detectConversations = on; send(.detectConversations, [b])
        case .sidetone: state.sidetone = on; send(.sidetone, [b])
        case .seamlessConnection: state.seamlessConnection = on; send(.seamlessConnection, [on ? 0 : 1])
        case .outsideDoubleTap: state.outsideDoubleTap = on; send(.outsideDoubleTap, [b])
        case .hiResAudio, .multipoint, .volumeLimit, .autoPowerOff: break
        }
    }
}
