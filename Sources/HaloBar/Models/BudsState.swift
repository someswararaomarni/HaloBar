import Foundation
import Observation

/// Which wire protocol a pair of earbuds speaks.
enum BudsFamily: String {
    case samsung = "Samsung Galaxy Buds"
    case oppo = "Realme / OnePlus / OPPO"
    case noise = "Noise"
    case sony = "Sony"
    case soundcore = "Soundcore"
    case nothing = "Nothing"
    case huawei = "Huawei"
    case pixel = "Google Pixel Buds"
    case xiaomi = "Xiaomi / Redmi"
    case jbl = "JBL"
}

enum NoiseMode: String, CaseIterable, Identifiable {
    case off, anc, ambient, adaptive
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "Off"
        case .anc: "Noise Cancel"
        case .ambient: "Ambient"
        case .adaptive: "Adaptive"
        }
    }

    var symbol: String {
        switch self {
        case .off: "circle.slash"
        case .anc: "shield.lefthalf.filled"
        case .ambient: "ear"
        case .adaptive: "sparkles"
        }
    }
}

enum WearState: Equatable {
    case unknown, wearing, outOfEar, inCase

    var label: String {
        switch self {
        case .unknown: ""
        case .wearing: "In ear"
        case .outOfEar: "Out of ear"
        case .inCase: "In case"
        }
    }
}

enum Side: String, CaseIterable, Identifiable {
    case left, right
    var id: String { rawValue }
    var title: String { self == .left ? "Left" : "Right" }
}

/// A generic "pick one of these" option, used for touch actions, EQ presets, ANC levels.
struct Choice: Identifiable, Hashable {
    let id: Int
    let title: String
    var symbol: String? = nil
}

/// Gesture identifiers. Samsung only has `.hold`; OPPO-family buds have all three.
enum Gesture: Int, CaseIterable, Identifiable {
    case doubleTap = 0x0201
    case tripleTap = 0x0301
    case hold = 0x0401
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .doubleTap: "Double tap"
        case .tripleTap: "Triple tap"
        case .hold: "Touch & hold"
        }
    }
}

struct GestureKey: Hashable {
    let side: Side
    let gesture: Gesture
}

enum ReportedFeature: Hashable {
    case anc, ancLevels, gameMode, hiRes, multipoint, linkedDevices, wearStatus
    case sidetone, volumeLimit, autoPowerOff, equalizer
    case gesture(Gesture)
}

/// A phone/computer the buds remember (multipoint list reported by Realme / OnePlus buds).
struct LinkedDevice: Identifiable, Equatable {
    let address: String      // "AA:BB:CC:DD:EE:FF"
    let name: String
    let connected: Bool
    let active: Bool         // the one currently playing through the buds
    var id: String { address }
    var isThisMac: Bool { address.caseInsensitiveCompare(LinkedDevice.thisMacAddress) == .orderedSame }

    /// This Mac's Bluetooth address, for spotting it in the list.
    static var thisMacAddress: String = ""
}

/// What the connected model can do. The UI only shows what is listed here.
struct Capabilities {
    var noiseModes: [NoiseMode] = []
    var ancLevels: [Choice] = []           // empty = no strength control
    var ambientVolumeMax: Int = 0          // 0 = no ambient volume control
    var eqPresets: [Choice] = []
    var gestures: [Gesture] = []
    var gestureActions: [Choice] = []
    var touchLock = false
    var findBuds = false
    var muteWhileFinding = false
    var gameMode = false
    var detectConversations = false
    var sidetone = false
    var seamlessConnection = false
    var outsideDoubleTap = false
    var hiResAudio = false
    var multipoint = false
    var linkedDevices = false
    var volumeLimit = false
    var autoPowerOff = false
}

/// Live state of the connected buds. Every field is optional/unknown until the buds report it.
@Observable
final class BudsState {
    var batteryLeft: Int?
    var batteryRight: Int?
    var batteryCase: Int?
    var chargingLeft = false
    var chargingRight = false
    var chargingCase = false
    var wearLeft: WearState = .unknown
    var wearRight: WearState = .unknown

    var noiseMode: NoiseMode?
    var ancLevel: Int?
    var ambientVolume: Int?
    var eqPreset: Int?
    var gameMode: Bool?
    var detectConversations: Bool?
    var detectConversationsDuration: Int?
    var sidetone: Bool?
    var seamlessConnection: Bool?
    var outsideDoubleTap: Bool?
    var hiResAudio: Bool?
    var multipoint: Bool?
    var volumeLimit: Bool?
    var autoPowerOff: Bool?
    var touchLocked: Bool?
    var gestureActions: [GestureKey: Int] = [:]

    var findingBuds = false
    var mutedLeft = false
    var mutedRight = false

    var firmware: String?
    var linkedDevices: [LinkedDevice] = []
    /// Features the buds confirmed by answering a query (Realme / OnePlus / OPPO report their own feature set).
    var reportedFeatures: Set<ReportedFeature> = []

    /// Lowest earbud battery, used for the menu bar label and low-battery alerts.
    var lowestBudBattery: Int? {
        [batteryLeft, batteryRight].compactMap { $0 }.min()
    }
}
