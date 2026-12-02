import SwiftUI

extension Color {
    static let budsAccent = Color(red: 0.36, green: 0.42, blue: 1.0)
    static let budsAccent2 = Color(red: 0.62, green: 0.36, blue: 0.98)
}

extension LinearGradient {
    static let buds = LinearGradient(colors: [.budsAccent, .budsAccent2],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Rounded, softly tinted container used for every section.
struct Card<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06))
        )
    }
}

struct BatteryRing: View {
    let label: String
    let symbol: String
    let level: Int?
    let charging: Bool
    let detail: String

    private var color: Color {
        guard let level else { return .secondary }
        if charging { return .green }
        return level <= 15 ? .red : level <= 30 ? .orange : .green
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(level ?? 0) / 100)
                    .stroke(color.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.5), value: level)
                VStack(spacing: 0) {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 1) {
                        if charging {
                            Image(systemName: "bolt.fill").font(.system(size: 8)).foregroundStyle(.green)
                        }
                        Text(level.map { "\($0)%" } ?? "—")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                }
            }
            .frame(width: 62, height: 62)
            VStack(spacing: 1) {
                Text(label).font(.system(size: 11, weight: .medium))
                Text(detail.isEmpty ? " " : detail)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Big icon tile used for noise-control modes.
struct ModeTile: View {
    let title: String
    let symbol: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .medium))
                    .frame(height: 20)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? AnyShapeStyle(LinearGradient.buds)
                                   : AnyShapeStyle(Color.primary.opacity(0.055)))
            )
            .shadow(color: selected ? Color.budsAccent.opacity(0.35) : .clear, radius: 6, y: 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.25), value: selected)
    }
}

/// Small rounded chip for presets.
struct Chip: View {
    let title: String
    var symbol: String? = nil
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).font(.system(size: 10)) }
                Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(
                Capsule().fill(selected ? AnyShapeStyle(LinearGradient.buds)
                                        : AnyShapeStyle(Color.primary.opacity(0.06)))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct SegmentedPills<T: Hashable>: View {
    let options: [(T, String)]
    let selection: T?
    let onSelect: (T) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, title in
                Chip(title: title, selected: selection == value) { onSelect(value) }
            }
        }
    }
}

/// A labelled switch row with an optional caption.
struct ToggleRow: View {
    let title: String
    var caption: String? = nil
    var symbol: String? = nil
    let isOn: Bool?
    let onChange: (Bool) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.budsAccent)
                    .frame(width: 18)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12))
                if let caption {
                    Text(caption).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            Spacer()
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
        .font(.system(size: 11))
    }
}
