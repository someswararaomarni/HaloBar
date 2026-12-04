import SwiftUI

/// Hover tracking without `@State` (the Command Line Tools toolchain lacks the SwiftUI macro plugin).
final class HoverState: ObservableObject {
    @Published var on = false
}

/// A Control Center–style module: translucent rounded platter with an optional title.
struct Module<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content
    @Environment(\.budsTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                if theme.dotted {
                    // Dot-matrix style heading: uppercase monospaced with a red dot.
                    HStack(spacing: 6) {
                        Circle().fill(nothingRed).frame(width: 5, height: 5)
                        Text(title.uppercased())
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .tracking(1.2)
                            .foregroundStyle(.primary.opacity(0.85))
                    }
                } else {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.85))
                }
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground())
    }
}

/// Small press-down feedback used on every custom button so taps feel immediate.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

/// Circular option like the macOS AirPods noise-control picker in Control Center.
struct CircleOption: View {
    @Environment(\.budsTheme) private var theme
    let title: String
    let symbol: String
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(selected ? AnyShapeStyle(theme.accent)
                                       : AnyShapeStyle(theme.control.opacity(hover.on ? 1.6 : 1)))
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(selected ? theme.onAccent : Color.primary)
                        .symbolEffect(.bounce, value: selected)
                }
                .frame(width: 34, height: 34)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hover.on = $0 }
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// NSMenu-style row: checkmark column, title, optional trailing text, accent highlight on hover.
struct MenuRow: View {
    @Environment(\.budsTheme) private var theme
    let title: String
    var symbol: String? = nil
    var checked = false
    var trailing: String? = nil
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .opacity(checked ? 1 : 0)
                    .frame(width: 12)
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 12)).frame(width: 16)
                }
                Text(title).font(.system(size: 13))
                Spacer()
                if let trailing {
                    Text(trailing).font(.system(size: 12)).foregroundStyle(hover.on ? theme.onAccent.opacity(0.8) : Color.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .foregroundStyle(hover.on ? theme.onAccent : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(hover.on ? theme.accent : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
    }
}

/// Label + native switch, as in System Settings.
struct SwitchRow: View {
    let title: String
    var caption: String? = nil
    let isOn: Bool?
    let onChange: (Bool) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13))
                if let caption {
                    Text(caption).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(get: { isOn ?? false }, set: onChange))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
    }
}

struct InfoRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
        }
        .font(.system(size: 12))
    }
}

/// Battery readout styled like the macOS Bluetooth menu: glyph + percentage.
struct BatteryLabel: View {
    let title: String
    let level: Int?
    let charging: Bool
    let detail: String

    private var symbol: String {
        if charging { return "battery.100percent.bolt" }
        guard let level else { return "battery.0percent" }
        switch level {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    private var tint: Color {
        guard let level, !charging else { return charging ? .green : .secondary }
        return level <= 15 ? .red : .primary
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(tint, .primary.opacity(0.5))
                    .contentTransition(.symbolEffect(.replace))
                Text(level.map { "\($0)%" } ?? "—")
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            BatteryBar(level: level, charging: charging)
            Text(detail.isEmpty ? " " : detail)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: level)
    }
}

/// Colour swatches for picking the earbuds' finish.
struct FinishPicker: View {
    @Environment(\.budsTheme) private var theme
    let selection: Finish
    let onSelect: (Finish) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 6), count: 9), alignment: .leading, spacing: 6) {
            ForEach(Finish.allCases) { f in
                Button { onSelect(f) } label: {
                    Circle()
                        .fill(f.swatch.gradient)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.5))
                        .padding(2)
                        .overlay(Circle().strokeBorder(theme.accent, lineWidth: selection == f ? 2 : 0))
                }
                .buttonStyle(PressableStyle())
                .help(f.title)
            }
        }
    }
}

/// Compact selectable option for grids (EQ presets). Accent fill when selected, hover tint otherwise.
struct OptionChip: View {
    @Environment(\.budsTheme) private var theme
    let title: String
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .foregroundStyle(selected ? theme.onAccent : Color.primary)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? AnyShapeStyle(theme.accent)
                                       : AnyShapeStyle(theme.control.opacity(hover.on ? 1.5 : 0.85)))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hover.on = $0 }
        .animation(.snappy(duration: 0.15), value: selected)
    }
}

/// Thin bar under each battery level; while charging it fills with a shimmer that sweeps across.
struct BatteryBar: View {
    let level: Int?
    let charging: Bool
    @Environment(\.budsTheme) private var theme
    @StateObject private var sweep = Appear()

    var body: some View {
        let fraction = CGFloat(level ?? 0) / 100
        let color: Color = (level ?? 100) <= 15 && !charging ? .red : (charging ? .green : theme.accent)
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(color).frame(width: g.size.width * fraction)
                    .animation(.easeOut(duration: 0.6), value: fraction)
                if charging {
                    LinearGradient(colors: [.clear, .white.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 18)
                        .offset(x: sweep.on ? g.size.width * fraction : -18)
                        .animation(.linear(duration: 1.3).repeatForever(autoreverses: false), value: sweep.on)
                        .mask(Capsule().frame(width: g.size.width * fraction).frame(maxWidth: .infinity, alignment: .leading))
                        .onAppear { DispatchQueue.main.async { sweep.on = true } }
                        .onDisappear { sweep.on = false }
                }
            }
        }
        .frame(width: 54, height: 4)
        .padding(.vertical, 2)
    }
}
