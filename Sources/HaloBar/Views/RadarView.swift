import IOBluetooth
import SwiftUI

/// Live Bluetooth signal strength of the connected buds, smoothed, with a warmer / colder trend,
/// so you can walk around and home in on them while they ring.
final class SignalTracker: ObservableObject {
    static let shared = SignalTracker()

    @Published private(set) var rssi: Double?
    @Published private(set) var trend: Trend = .steady
    enum Trend { case warmer, colder, steady }

    private var timer: Timer?
    private var history: [(Date, Double)] = []
    private var users = 0

    func start() {
        users += 1
        guard timer == nil else { return }
        history = []
        rssi = nil
        timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in self?.sample() }
        sample()
    }

    func stop() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        timer?.invalidate()
        timer = nil
    }

    private func sample() {
        // The panel's views stay alive while it is hidden; don't poll then.
        guard DeviceManager.shared.panelVisible || CommandLine.arguments.contains("--radar-test") else { return }
        guard let device = DeviceManager.shared.session?.device, BluetoothLink.isConnected(device), !reading else { return }
        // IOBluetoothDevice.rawRSSI() is a cached value that rarely changes; the Bluetooth system report
        // carries a fresh reading for each connected device, so ask it (takes well under 0.1 s).
        reading = true
        let address = (device.addressString ?? "").replacingOccurrences(of: "-", with: ":").uppercased()
        DispatchQueue.global(qos: .userInitiated).async {
            let live = Self.reportRSSI(address: address)
            DispatchQueue.main.async {
                self.reading = false
                let raw = live ?? Int(device.rawRSSI())
                guard raw != 127, raw < 0 else { return }   // 127 = not available yet
                self.add(raw)
            }
        }
    }

    private var reading = false

    static func reportRSSI(address: String) -> Int? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return parseRSSI(data, address: address)
    }

    /// The RSSI of the connected device with this address in `system_profiler SPBluetoothDataType -json`.
    static func parseRSSI(_ data: Data, address: String) -> Int? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        for section in sections {
            for entry in section["device_connected"] as? [[String: Any]] ?? [] {
                for (_, value) in entry {
                    guard let info = value as? [String: Any],
                          (info["device_address"] as? String)?.uppercased() == address,
                          let r = (info["device_rssi"] as? String).flatMap({ Int($0) }) else { continue }
                    return r
                }
            }
        }
        return nil
    }

    private func add(_ raw: Int) {
        let smoothed = rssi.map { $0 * 0.6 + Double(raw) * 0.4 } ?? Double(raw)
        rssi = smoothed
        if CommandLine.arguments.contains("--radar-test") { LogFile.append("radar raw=\(raw) smoothed=\(Int(smoothed)) trend=\(trend)") }
        history.append((.now, smoothed))
        history.removeAll { Date.now.timeIntervalSince($0.0) > 4 }
        // Compare with ~2.5 s ago; a few dB either way is noise.
        if let old = history.first(where: { Date.now.timeIntervalSince($0.0) >= 2.2 })?.1 {
            let d = smoothed - old
            trend = d > 2.5 ? .warmer : d < -2.5 ? .colder : .steady
        }
    }

    /// 0 (far) … 1 (right next to the Mac), from about -90 dBm to -35 dBm.
    static func proximity(_ rssi: Double) -> Double { min(1, max(0, (rssi + 90) / 55)) }

    static func label(_ rssi: Double) -> String {
        switch rssi {
        case (-50)...: "Very close"
        case (-62)...: "Close"
        case (-74)...: "Nearby"
        case (-84)...: "Further away"
        default: "Far away"
        }
    }
}

/// Sonar-style radar: rings pulse out from the Mac, and the buds' dot moves in as the signal gets stronger.
struct RadarView: View {
    @ObservedObject var tracker = SignalTracker.shared
    @Environment(\.budsTheme) private var theme
    @StateObject private var pulse = Appear()

    var body: some View {
        let p = tracker.rssi.map(SignalTracker.proximity)
        VStack(spacing: 8) {
            ZStack {
                ForEach(0..<3) { i in
                    Circle().stroke(theme.accent.opacity(0.18), lineWidth: 1)
                        .frame(width: CGFloat(50 + i * 40), height: CGFloat(50 + i * 40))
                }
                // Sonar sweep rings.
                ForEach(0..<2) { i in
                    Circle().stroke(theme.accent.opacity(pulse.on ? 0 : 0.5), lineWidth: 2)
                        .frame(width: pulse.on ? 140 : 12, height: pulse.on ? 140 : 12)
                        .animation(.easeOut(duration: 2).repeatForever(autoreverses: false).delay(Double(i)), value: pulse.on)
                }
                Image(systemName: "laptopcomputer").font(.system(size: 14)).foregroundStyle(.secondary)
                if let p {
                    // The closer the buds, the nearer the centre (and the bigger) their dot.
                    let r = (1 - p) * 62 + 10
                    Image(systemName: "earbuds")
                        .font(.system(size: 11 + p * 7, weight: .bold))
                        .foregroundStyle(theme.onAccent)
                        .frame(width: 26 + p * 8, height: 26 + p * 8)
                        .background(Circle().fill(theme.accent).shadow(color: theme.accent.opacity(0.6), radius: 6))
                        .offset(x: r * 0.6, y: -r * 0.8)
                        .animation(.spring(response: 0.6, dampingFraction: 0.75), value: p)
                }
            }
            .frame(height: 150)
            .clipped()

            if let rssi = tracker.rssi {
                Text(SignalTracker.label(rssi)).font(.system(size: 15, weight: .semibold))
                HStack(spacing: 6) {
                    switch tracker.trend {
                    case .warmer: Label("Warmer", systemImage: "arrow.up.circle.fill").foregroundStyle(.green)
                    case .colder: Label("Colder", systemImage: "arrow.down.circle.fill").foregroundStyle(.orange)
                    case .steady: Label("Keep moving", systemImage: "figure.walk").foregroundStyle(.secondary)
                    }
                    Text("· \(Int(rssi)) dBm").foregroundStyle(.tertiary).monospacedDigit()
                }
                .font(.system(size: 11.5, weight: .medium))
                .animation(.snappy, value: tracker.trend)
            } else {
                Text("Reading signal…").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Text("Signal is measured from this Mac, so carry your MacBook while you search.")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .onAppear { tracker.start(); DispatchQueue.main.async { pulse.on = true } }
        .onDisappear { tracker.stop() }
    }
}
