import SwiftUI

/// "Devices": other Bluetooth devices connected to this Mac that report a battery, like the Batteries widget.
struct MacDevicesModule: View {
    /// The buds HaloBar already shows above, left out of this list.
    var excluding: String?
    /// When buds aren't connected, the list only appears if there is something to show.
    var hideWhenEmpty = false

    var body: some View {
        let monitor = MacDevices.shared
        let skip = excluding.map(Self.normalize)
        let list = monitor.devices.filter { $0.address.map(Self.normalize) != skip }
        if !(hideWhenEmpty && list.isEmpty) {
        Module(title: "Devices") {
            VStack(alignment: .leading, spacing: 8) {
                if list.isEmpty {
                    Text(monitor.loaded ? "No other Bluetooth devices with a battery are connected to this Mac."
                                        : "Looking for devices…")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(list) { DeviceBatteryRow(device: $0) }
                }
            }
        }
        }
    }

    static func normalize(_ a: String) -> String { a.replacingOccurrences(of: "-", with: ":").uppercased() }
}

struct DeviceBatteryRow: View {
    let device: MacDevices.Device
    @Environment(\.budsTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: device.symbol)
                .font(.system(size: 14))
                .foregroundStyle(theme.onAccent)
                .frame(width: 30, height: 30)
                .background(Circle().fill(theme.accent))
            Text(device.name).font(.system(size: 12.5)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            HStack(spacing: 8) {
                ForEach(Array(device.levels.enumerated()), id: \.offset) { _, l in
                    HStack(spacing: 3) {
                        if !l.label.isEmpty { Text(l.label).font(.system(size: 10)).foregroundStyle(.secondary) }
                        Image(systemName: device.charging ? "battery.100percent.bolt" : Self.symbol(l.percent))
                            .font(.system(size: 11))
                            .foregroundStyle(l.percent <= 15 && !device.charging ? Color.red : Color.secondary)
                        Text("\(l.percent)%").font(.system(size: 11.5, weight: .medium)).monospacedDigit()
                    }
                }
            }
        }
    }

    static func symbol(_ p: Int) -> String {
        switch p {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}
