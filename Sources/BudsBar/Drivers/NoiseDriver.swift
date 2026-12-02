import Foundation

/// Noise earbuds (e.g. Buds VS102 Plus). Their control protocol isn't documented anywhere yet, so this
/// driver only provides the basics that need no vendor commands: connection, switching, Auto Switch to Mac,
/// and a diagnostics report of the buds' Bluetooth services to build full support from.
final class NoiseDriver: BudsDriver {
    let name: String
    let state = BudsState()
    weak var transport: BudsTransport?

    init(name: String) { self.name = name }

    static func matches(_ name: String) -> Bool {
        let n = name.lowercased()
        if n.contains("noise") { return true }
        // Noise models often advertise without the brand, e.g. "Buds VS102 Plus".
        return n.range(of: #"\bvs ?1\d\d\b"#, options: .regularExpression) != nil
    }

    var family: BudsFamily { .noise }
    var modelName: String { name }
    /// No control channel: the session connects without one.
    var serviceUUIDs: [[UInt8]] { [] }
    var capabilities: Capabilities { Capabilities() }

    func start() {}
    func receive(_ bytes: [UInt8]) {}
    func setNoiseMode(_ mode: NoiseMode) {}
    func setGesture(_ key: GestureKey, action: Int) {}
    func setFindBuds(_ on: Bool) {}
    func setToggle(_ toggle: BudsToggle, _ on: Bool) {}
}
