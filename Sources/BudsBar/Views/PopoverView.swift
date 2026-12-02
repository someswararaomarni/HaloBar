import AppKit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case sound = "Sound", controls = "Controls", device = "Device"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .sound: "waveform"
        case .controls: "hand.tap"
        case .device: "info.circle"
        }
    }
}

struct PopoverView: View {
    let manager: DeviceManager
    @AppStorage("tab") private var tab: Tab = .sound

    var body: some View {
        VStack(spacing: 10) {
            HeaderView(manager: manager)

            if let session = manager.session {
                switch session.status {
                case .connected:
                    ConnectedView(session: session, tab: $tab)
                case .connecting:
                    StatusCard(symbol: "antenna.radiowaves.left.and.right", title: "Talking to your buds…",
                               message: "Opening the control channel.", busy: true)
                case .failed(let message):
                    StatusCard(symbol: "exclamationmark.triangle", title: "Couldn't reach the controls",
                               message: message, actionTitle: "Try again") { manager.retry() }
                case .closed:
                    DeviceListView(manager: manager)
                }
            } else {
                DeviceListView(manager: manager)
            }

            FooterView(manager: manager)
        }
        .padding(12)
        .frame(width: 372)
        .onAppear { manager.refresh() }
    }
}

// MARK: Header

struct HeaderView: View {
    let manager: DeviceManager

    var body: some View {
        let session = manager.session
        let connected = session?.status == .connected
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LinearGradient.buds)
                Image(systemName: "earbuds").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Menu {
                    ForEach(manager.devices) { buds in
                        Button {
                            manager.connect(buds)
                        } label: {
                            Label(buds.name, systemImage: buds.isConnected ? "checkmark.circle.fill" : "circle")
                        }
                    }
                    if manager.devices.isEmpty { Text("No supported buds paired") }
                    Divider()
                    Button("Refresh") { manager.refresh() }
                } label: {
                    HStack(spacing: 3) {
                        Text(session?.device.name ?? "BudsBar").font(.system(size: 13, weight: .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                HStack(spacing: 4) {
                    Circle().fill(connected ? Color.green : Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                    Text(connected ? (session?.driver.family.rawValue ?? "") : "Not connected")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let session, let buds = manager.devices.first(where: { $0.id == session.address }) {
                Button {
                    manager.disconnect(buds)
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                }
                .buttonStyle(.plain)
                .help("Disconnect from this Mac")
            }
        }
    }
}

// MARK: Connected

struct ConnectedView: View {
    let session: BudsSession
    @Binding var tab: Tab

    var body: some View {
        let driver = session.driver
        let state = driver.state
        let caps = driver.capabilities

        VStack(spacing: 10) {
            Card {
                HStack(spacing: 4) {
                    BatteryRing(label: "Left", symbol: "l.circle", level: state.batteryLeft,
                                charging: state.chargingLeft, detail: state.wearLeft.label)
                    BatteryRing(label: "Right", symbol: "r.circle", level: state.batteryRight,
                                charging: state.chargingRight, detail: state.wearRight.label)
                    BatteryRing(label: "Case", symbol: "earbuds.case", level: state.batteryCase,
                                charging: state.chargingCase, detail: "")
                }
            }

            if !caps.noiseModes.isEmpty {
                Card(title: "Noise control") {
                    HStack(spacing: 6) {
                        ForEach(caps.noiseModes) { mode in
                            ModeTile(title: mode.title, symbol: mode.symbol, selected: state.noiseMode == mode) {
                                driver.setNoiseMode(mode)
                            }
                        }
                    }
                    if state.noiseMode == .anc, !caps.ancLevels.isEmpty {
                        LabeledRow(title: "Strength") {
                            SegmentedPills(options: caps.ancLevels.map { ($0.id, $0.title) },
                                           selection: state.ancLevel) { driver.setAncLevel($0) }
                        }
                    }
                    if state.noiseMode == .ambient, caps.ambientVolumeMax > 0 {
                        LabeledRow(title: "Ambient level") {
                            Slider(value: Binding(
                                get: { Double(state.ambientVolume ?? 0) },
                                set: { driver.setAmbientVolume(Int($0.rounded())) }),
                                   in: 0...Double(caps.ambientVolumeMax), step: 1)
                            .controlSize(.small)
                        }
                    }
                }
            }

            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { t in Label(t.rawValue, systemImage: t.symbol).tag(t) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Group {
                switch tab {
                case .sound: SoundTab(driver: driver)
                case .controls: ControlsTab(driver: driver)
                case .device: DeviceTab(session: session)
                }
            }
            .transition(.opacity)
        }
    }
}

struct LabeledRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
            content
        }
    }
}

// MARK: Not connected

struct DeviceListView: View {
    let manager: DeviceManager

    var body: some View {
        if manager.devices.isEmpty {
            StatusCard(symbol: "earbuds", title: "No supported earbuds paired",
                       message: "Put your Galaxy Buds or Realme / OnePlus buds in pairing mode and pair them in Bluetooth Settings.",
                       actionTitle: "Open Bluetooth Settings") { openBluetoothSettings() }
        } else {
            Card(title: "Your earbuds") {
                VStack(spacing: 8) {
                    ForEach(manager.devices) { buds in
                        HStack(spacing: 10) {
                            Image(systemName: "earbuds")
                                .foregroundStyle(buds.isConnected ? Color.budsAccent : .secondary)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(buds.name).font(.system(size: 12, weight: .medium))
                                Text(buds.isConnected ? "Connected" : buds.family.rawValue)
                                    .font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if manager.connectingID == buds.id {
                                ProgressView().controlSize(.small)
                            } else {
                                Button(buds.isConnected ? "Open" : "Connect") { manager.connect(buds) }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.budsAccent)
                                    .controlSize(.small)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct StatusCard: View {
    let symbol: String
    let title: String
    let message: String
    var busy = false
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        Card {
            VStack(spacing: 8) {
                if busy {
                    ProgressView().controlSize(.regular).padding(.bottom, 2)
                } else {
                    Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(LinearGradient.buds)
                }
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(message).font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(.borderedProminent).tint(.budsAccent).controlSize(.small)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

// MARK: Footer

struct FooterView: View {
    let manager: DeviceManager

    var body: some View {
        HStack {
            Button {
                openBluetoothSettings()
            } label: {
                Label("Bluetooth Settings", systemImage: "gearshape")
            }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }
}

func openBluetoothSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
        NSWorkspace.shared.open(url)
    }
}
