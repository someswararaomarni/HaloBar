import AppKit
import SwiftUI
import WidgetKit

/// HaloBar widgets. The app writes ~/Library/Application Support/HaloBar/widget.json; the sandboxed
/// extension reads it through a read-only file exception and opens halobar://open when clicked.
struct Snapshot: Codable {
    var name: String?
    var brand: String?
    var accent: String?
    var connected: Bool
    var left: Int?, right: Int?, caseLevel: Int?
    var chargingLeft = false, chargingRight = false, chargingCase = false
    var headphones = false
    var noise: String?
    var noiseMode: String?
    var forecast: Date?
    var modes: [String] = []
    var history: [Int] = []
    var updated: Date

    static let sample = Snapshot(name: "Galaxy Buds4 Pro", brand: "samsung", connected: true, left: 82, right: 76, caseLevel: 54,
                                 noise: "Noise Cancel", noiseMode: "anc", modes: ["off", "anc", "ambient"], history: [100, 96, 91, 88, 84, 80, 76], updated: .now)

    static func load() -> Snapshot? {
        // In the sandbox NSHomeDirectory() is the container; the real home is the part before /Library/Containers.
        let home = NSHomeDirectory().components(separatedBy: "/Library/Containers").first ?? NSHomeDirectory()
        let url = URL(fileURLWithPath: home + "/Library/Application Support/HaloBar/widget.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(Snapshot.self, from: data)
    }
}

struct Entry: TimelineEntry { let date: Date; let snap: Snapshot? }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snap: .sample) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snap: context.isPreview ? (Snapshot.load() ?? .sample) : Snapshot.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now, snap: Snapshot.load())], policy: .after(.now.addingTimeInterval(900))))
    }
}

func accent(_ s: Snapshot) -> Color {
    if let hex = s.accent, let v = UInt32(hex, radix: 16) {
        let c = NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        return Color(nsColor: c)
    }
    return accent(s.brand)
}

func accent(_ brand: String?) -> Color {
    let pairs: [String: (UInt32, UInt32)] = [
        "samsung": (0x7B3FF2, 0xA57BFF), "oneplus": (0xE5303F, 0xFF5F6A), "noise": (0x2563EB, 0x60A5FA),
        "sony": (0x3F3F46, 0xD4D4D8), "soundcore": (0x0284C7, 0x38BDF8), "nothing": (0x111111, 0xF2F2F2),
        "huawei": (0xC2410C, 0xFB923C), "pixel": (0xD9485F, 0xFF8597), "xiaomi": (0xC026D3, 0xE879F9),
        "jbl": (0x4D8C00, 0xA6E22E), "realme": (0x0E9C9C, 0x3DD6C6),
    ]
    guard let (l, d) = pairs[brand ?? ""] else { return .accentColor }
    func c(_ v: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
    return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? c(d) : c(l) })
}

struct Ring: View {
    let label: String
    let level: Int?
    let charging: Bool
    let tint: Color
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 5)
                Circle().trim(from: 0, to: CGFloat(level ?? 0) / 100)
                    .stroke((level ?? 100) <= 15 ? Color.red : tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if charging {
                    Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(tint)
                } else {
                    Text(level.map { "\($0)" } ?? "–").font(.system(size: 12, weight: .semibold, design: .rounded))
                }
            }
            .frame(width: 38, height: 38)
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
}

struct BatteryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    var body: some View {
        if let s = entry.snap {
            let tint = accent(s)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: s.headphones ? "headphones" : "earbuds").foregroundStyle(tint)
                        Text(s.name ?? "HaloBar").font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    }
                    HStack(spacing: 10) {
                        if s.headphones {
                            Ring(label: "Headset", level: s.left ?? s.right, charging: s.chargingLeft, tint: tint)
                        } else {
                            Ring(label: "L", level: s.left, charging: s.chargingLeft, tint: tint)
                            Ring(label: "R", level: s.right, charging: s.chargingRight, tint: tint)
                            if family != .systemSmall || s.caseLevel != nil {
                                Ring(label: "Case", level: s.caseLevel, charging: s.chargingCase, tint: tint)
                            }
                        }
                    }
                    Text(s.connected ? (s.forecast.map { "Until \($0.formatted(date: .omitted, time: .shortened))" }
                                        ?? (family == .systemMedium && !s.modes.isEmpty ? "Connected" : (s.noise ?? "Connected"))) : "Not connected · last seen \(s.updated.formatted(.relative(presentation: .named)))")
                        .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                .opacity(s.connected ? 1 : 0.55)
                if family == .systemMedium {
                    if s.connected, !s.modes.isEmpty {
                        ModeButtons(modes: s.modes, current: s.noiseMode, tint: tint)
                    } else {
                        Spark(values: s.history, tint: tint)
                    }
                }
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "earbuds").font(.title2)
                Text("Open HaloBar and connect your buds").font(.system(size: 11)).multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
        }
    }
}

/// Noise control buttons. Each is a link to halobar://noise/<mode>, which HaloBar handles in the background.
struct ModeButtons: View {
    let modes: [String]
    let current: String?
    let tint: Color

    static func info(_ m: String) -> (String, String) {
        switch m {
        case "off": ("Off", "person.fill")
        case "anc": ("Noise Cancel", "person.and.background.dotted")
        case "ambient": ("Transparency", "person.wave.2.fill")
        default: ("Adaptive", "waveform.and.person.filled")
        }
    }

    var body: some View {
        VStack(spacing: 5) {
            ForEach(modes, id: \.self) { m in
                let (title, symbol) = Self.info(m)
                let on = m == current
                Link(destination: URL(string: "halobar://noise/\(m)")!) {
                    HStack(spacing: 6) {
                        Image(systemName: symbol).font(.system(size: 11)).frame(width: 16)
                        Text(title).font(.system(size: 11, weight: on ? .semibold : .regular)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .background(on ? tint : Color.primary.opacity(0.07), in: Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct Spark: View {
    let values: [Int]
    let tint: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Last 24 hours").font(.system(size: 10)).foregroundStyle(.secondary)
            GeometryReader { g in
                if values.count > 1 {
                    Path { p in
                        for (i, v) in values.enumerated() {
                            let pt = CGPoint(x: g.size.width * CGFloat(i) / CGFloat(values.count - 1),
                                             y: g.size.height * (1 - CGFloat(v) / 100))
                            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                        }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                } else {
                    Text("Collecting…").font(.system(size: 10)).foregroundStyle(.tertiary)
                }
            }
        }
    }
}

struct BatteryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.halobar.battery", provider: Provider()) { entry in
            BatteryView(entry: entry)
                .widgetURL(URL(string: "halobar://open"))
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Buds Battery")
        .description("Battery for your earbuds, case or headphones. The medium size adds noise control buttons.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct HaloBarWidgets: WidgetBundle {
    var body: some Widget { BatteryWidget() }
}
