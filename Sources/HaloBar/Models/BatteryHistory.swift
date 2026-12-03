import Foundation
import Observation
import WidgetKit

/// Records battery levels while buds are connected (one file per device, last 14 days), estimates
/// battery health from how fast each bud drains, and writes the snapshot the widgets show.
@Observable
final class BatteryHistory {
    static let shared = BatteryHistory()

    struct Sample: Codable, Equatable {
        var t: Date
        var l: Int?, r: Int?, c: Int?
        var cl = false, cr = false
    }

    struct Health: Equatable {
        /// Percent per hour while in use, per bud.
        var leftRate: Double?, rightRate: Double?
        var hoursLogged: Double
        /// Estimated listening time from 100 % at the average drain rate.
        var fullChargeHours: Double? {
            let rates = [leftRate, rightRate].compactMap { $0 }
            guard !rates.isEmpty else { return nil }
            return 100 / rates.max()!
        }
        /// One bud draining noticeably faster usually means its battery is wearing out.
        var imbalance: Double? {
            guard let l = leftRate, let r = rightRate, min(l, r) > 0 else { return nil }
            return max(l, r) / min(l, r) - 1
        }
        var weakerSide: String? {
            guard let l = leftRate, let r = rightRate, (imbalance ?? 0) > 0.3 else { return nil }
            return l > r ? "Left" : "Right"
        }
    }

    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/HaloBar", isDirectory: true)
    static let keep: TimeInterval = 14 * 24 * 3600

    private(set) var samples: [Sample] = []
    private(set) var address: String?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastWidgetReload = Date.distantPast
    @ObservationIgnored private var lastWidgetKey = ""

    func start() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.tick() }
        observe()
    }

    /// Updates the widget as soon as the connection, noise mode or battery changes, not only on the 30 s tick.
    private func observe() {
        withObservationTracking {
            let m = DeviceManager.shared
            _ = m.session?.status
            if let s = m.session?.driver.state {
                _ = (s.noiseMode, s.batteryLeft, s.batteryRight, s.batteryCase, s.chargingLeft, s.chargingRight)
            }
        } onChange: { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard let self else { return }
                let m = DeviceManager.shared
                self.writeWidget(m.session?.status == .connected ? m.session : nil)
                self.observe()
            }
        }
    }

    private func file(_ address: String) -> URL {
        Self.folder.appendingPathComponent("history-\(address.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")).json")
    }

    func load(_ address: String) {
        guard address != self.address else { return }
        self.address = address
        let data = try? Data(contentsOf: file(address))
        samples = data.flatMap { try? JSONDecoder().decode([Sample].self, from: $0) } ?? []
    }

    func tick() {
        let manager = DeviceManager.shared
        guard let session = manager.session, session.status == .connected else { writeWidget(nil); return }
        load(session.address)
        let s = session.driver.state
        let sample = Sample(t: .now, l: s.batteryLeft, r: s.batteryRight, c: s.batteryCase, cl: s.chargingLeft, cr: s.chargingRight)
        if sample.l != nil || sample.r != nil {
            let last = samples.last
            let changed = last.map { ($0.l, $0.r, $0.c, $0.cl, $0.cr) != (sample.l, sample.r, sample.c, sample.cl, sample.cr) } ?? true
            if changed || Date.now.timeIntervalSince(last?.t ?? .distantPast) > 600 {
                samples.append(sample)
                samples.removeAll { Date.now.timeIntervalSince($0.t) > Self.keep }
                if let data = try? JSONEncoder().encode(samples) { try? data.write(to: file(session.address), options: .atomic) }
            }
        }
        writeWidget(session)
    }

    var health: Health { Self.health(samples) }

    /// Drain per bud from consecutive discharging samples less than 30 minutes apart.
    static func health(_ samples: [Sample]) -> Health {
        var drop = (l: 0.0, r: 0.0), hours = (l: 0.0, r: 0.0)
        for (a, b) in zip(samples, samples.dropFirst()) {
            let dt = b.t.timeIntervalSince(a.t) / 3600
            guard dt > 0, dt < 0.5 else { continue }
            if let x = a.l, let y = b.l, !a.cl, !b.cl, y <= x { drop.l += Double(x - y); hours.l += dt }
            if let x = a.r, let y = b.r, !a.cr, !b.cr, y <= x { drop.r += Double(x - y); hours.r += dt }
        }
        // At least an hour of use and some drain before estimating anything.
        func rate(_ d: Double, _ h: Double) -> Double? { h >= 1 && d >= 5 ? d / h : nil }
        return Health(leftRate: rate(drop.l, hours.l), rightRate: rate(drop.r, hours.r), hoursLogged: max(hours.l, hours.r))
    }

    // MARK: Widget snapshot

    struct WidgetSnapshot: Codable {
        var name: String?
        var brand: String?
        var accent: String?   // custom colour picked in HaloBar, hex
        var connected: Bool
        var left: Int?, right: Int?, caseLevel: Int?
        var chargingLeft = false, chargingRight = false, chargingCase = false
        var headphones = false
        var noise: String?
        var noiseMode: String?     // NoiseMode raw value
        var modes: [String] = []   // noise modes the buds support
        var history: [Int] = []   // lowest bud, last 24 h
        var updated: Date
    }

    static let widgetFile = folder.appendingPathComponent("widget.json")

    private func writeWidget(_ session: BudsSession?) {
        var snap = (try? Data(contentsOf: Self.widgetFile)).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
            ?? WidgetSnapshot(connected: false, updated: .now)
        if let session {
            let s = session.driver.state
            snap = WidgetSnapshot(name: session.driver.modelName, brand: ThemeBrand.of(family: session.driver.family, name: session.driver.modelName).map { "\($0)" },
                                  accent: UserDefaults.standard.string(forKey: "accent.\(session.address)"), connected: true,
                                  left: s.batteryLeft, right: s.batteryRight, caseLevel: s.batteryCase,
                                  chargingLeft: s.chargingLeft, chargingRight: s.chargingRight, chargingCase: s.chargingCase,
                                  headphones: session.driver.isHeadphones, noise: s.noiseMode?.shortTitle,
                                  noiseMode: s.noiseMode?.rawValue, modes: session.driver.capabilities.noiseModes.map(\.rawValue),
                                  history: samples.filter { Date.now.timeIntervalSince($0.t) < 86400 }
                                      .compactMap { [$0.l, $0.r].compactMap { $0 }.min() },
                                  updated: .now)
        } else {
            snap.connected = false   // keep the last known levels, greyed out
        }
        let key = "\(snap.connected)\(snap.accent ?? "")\(snap.left ?? -1)\(snap.right ?? -1)\(snap.caseLevel ?? -1)\(snap.noise ?? "")\(snap.chargingLeft)\(snap.chargingRight)"
        guard key != lastWidgetKey else { return }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(snap) { try? data.write(to: Self.widgetFile, options: .atomic) }
        // Connection and noise mode changes show right away; battery-only changes at most once a minute.
        let old = lastWidgetKey
        let urgent = old.isEmpty || !old.hasPrefix("\(snap.connected)") || !old.contains(snap.noise ?? "§")
        lastWidgetKey = key
        if urgent || Date.now.timeIntervalSince(lastWidgetReload) > 60 {
            lastWidgetReload = .now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
