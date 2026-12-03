import Charts
import SwiftUI

/// Battery chart for the last 24 hours or 7 days, plus the health estimate.
struct BatteryHistoryModule: View {
    let headphones: Bool
    @AppStorage("historyRange") private var range = 1
    @Environment(\.budsTheme) private var theme

    var body: some View {
        let history = BatteryHistory.shared
        let since = Date.now.addingTimeInterval(-Double(range) * 86400)
        let points = history.samples.filter { $0.t >= since }
        let health = history.health

        Module(title: "Battery History") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("", selection: $range) {
                    Text("24 Hours").tag(1)
                    Text("7 Days").tag(7)
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small)

                if points.count < 2 {
                    Text("Collecting data. The chart fills in as you use your \(headphones ? "headphones" : "buds") with this Mac.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .multilineTextAlignment(.center)
                } else {
                    Chart {
                        ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                            if let l = p.l {
                                LineMark(x: .value("Time", p.t), y: .value("%", l), series: .value("Side", headphones ? "Battery" : "Left"))
                                    .foregroundStyle(by: .value("Side", headphones ? "Battery" : "Left"))
                            }
                            if !headphones, let r = p.r {
                                LineMark(x: .value("Time", p.t), y: .value("%", r), series: .value("Side", "Right"))
                                    .foregroundStyle(by: .value("Side", "Right"))
                            }
                        }
                    }
                    .chartForegroundStyleScale(["Left": theme.accent, "Battery": theme.accent, "Right": Color.secondary])
                    .chartYScale(domain: 0...100)
                    .chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisGridLine(); AxisValueLabel() } }
                    .chartLegend(headphones ? .hidden : .visible)
                    .frame(height: 110)
                }

                Divider()
                if let hours = health.fullChargeHours {
                    InfoRow(title: "Estimated playtime", value: String(format: "≈ %.1f h per charge", hours))
                    if let l = health.leftRate, !headphones { InfoRow(title: "Left drain", value: String(format: "%.0f %% / h", l)) }
                    if let r = health.rightRate, !headphones { InfoRow(title: "Right drain", value: String(format: "%.0f %% / h", r)) }
                    if let side = health.weakerSide {
                        Label("\(side) bud drains \(Int((health.imbalance ?? 0) * 100)) % faster; its battery may be wearing out.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11)).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Label("Battery health looks normal", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 11)).foregroundStyle(.green)
                    }
                } else {
                    Text("Health estimate appears after about an hour of listening.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Global shortcuts and the halobar:// commands for Shortcuts and Focus.
struct ShortcutsModule: View {
    @AppStorage("globalShortcuts") private var enabled = true
    @AppStorage("showShortcutURLs") private var showURLs = false

    var body: some View {
        Module(title: "Shortcuts") {
            VStack(alignment: .leading, spacing: 8) {
                SwitchRow(title: "Global Keyboard Shortcuts", caption: "Work in any app", isOn: enabled) {
                    enabled = $0
                    HotKeys.enabled = $0
                }
                if enabled {
                    ForEach(HotKeys.all) { s in
                        HStack {
                            Text(s.title).font(.system(size: 12))
                            Spacer()
                            Text(s.display).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                        }
                    }
                }
                DisclosureGroup(isExpanded: $showURLs) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("In the Shortcuts app, add an **Open URL** action with one of these. To change modes with a Focus, create a Personal Automation: **When a Focus turns on → Open URL**.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(["halobar://noise/anc", "halobar://noise/ambient", "halobar://noise/off", "halobar://noise/cycle",
                                 "halobar://connect", "halobar://disconnect", "halobar://send-to-phone", "halobar://game/on", "halobar://open"], id: \.self) { url in
                            HStack {
                                Text(url).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                                Spacer()
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(url, forType: .string)
                                } label: { Image(systemName: "doc.on.doc") }
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                            }
                        }
                        Button("Open Shortcuts") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app")) }
                            .controlSize(.small)
                    }
                    .padding(.top, 4)
                } label: {
                    Text("Shortcuts app & Focus").font(.system(size: 12))
                }
            }
        }
    }
}
