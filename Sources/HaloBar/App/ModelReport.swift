import AppKit
import Foundation

/// Opens a pre-filled GitHub issue saying which model the user has and what HaloBar could read from it,
/// so untested brands can be marked as verified. Nothing is sent until the user submits it on GitHub,
/// and the Bluetooth address is never included.
enum ModelReport {
    static func body(_ session: BudsSession) -> String {
        let d = session.driver, s = d.state, c = d.capabilities
        func yes(_ v: Bool) -> String { v ? "yes" : "no" }
        let battery = [("Left", s.batteryLeft), ("Right", s.batteryRight), ("Case", s.batteryCase)]
            .map { "\($0.0): \($0.1.map { "\($0)%" } ?? "not reported")" }.joined(separator: ", ")
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return """
        **Model:** \(d.modelName)
        **Brand / protocol:** \(d.family.rawValue)
        **Firmware:** \(s.firmware ?? "not reported")
        **HaloBar:** \(Updater.currentVersion) on macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)

        **What HaloBar read**
        - Connection: \(session.status == .connected ? "connected" : "not connected")
        - Battery: \(battery)
        - Noise modes offered: \(c.noiseModes.map(\.title).joined(separator: ", ").ifEmpty("none"))
        - Current noise mode: \(s.noiseMode?.title ?? "not reported")
        - EQ presets: \(c.eqPresets.isEmpty ? "none" : "\(c.eqPresets.count)")
        - Game mode: \(yes(c.gameMode)) · Find buds: \(yes(c.findBuds))

        **Does it work?** (please fill in)
        - [ ] Battery is correct
        - [ ] Changing noise control works
        - [ ] EQ / other settings work

        Anything else:
        """
    }

    static func open(_ session: BudsSession) {
        var c = URLComponents(string: "https://github.com/\(Updater.repo)/issues/new")!
        c.queryItems = [
            URLQueryItem(name: "title", value: "Model report: \(session.driver.modelName)"),
            URLQueryItem(name: "body", value: body(session)),
            URLQueryItem(name: "labels", value: "model report"),
        ]
        if let url = c.url { NSWorkspace.shared.open(url) }
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
