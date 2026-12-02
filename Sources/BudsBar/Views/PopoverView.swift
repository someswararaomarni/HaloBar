import AppKit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case sound = "Sound", controls = "Controls", device = "Device"
    var id: String { rawValue }
}

extension NoiseMode {
    /// Same glyphs macOS uses for AirPods listening modes.
    var macSymbol: String {
        switch self {
        case .off: "person.fill"
        case .anc: "person.and.background.dotted"
        case .ambient: "person.wave.2.fill"
        case .adaptive: "waveform.and.person.filled"
        }
    }

    var shortTitle: String {
        switch self {
        case .off: "Off"
        case .anc: "Noise Cancel"
        case .ambient: "Transparency"
        case .adaptive: "Adaptive"
        }
    }
}

struct PopoverView: View {
    let manager: DeviceManager
    @AppStorage("tab") private var tab: Tab = .sound

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HeaderView(manager: manager)

            if let session = manager.session {
                switch session.status {
                case .connected:
                    ConnectedView(session: session, tab: $tab)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                case .connecting:
                    HeroView(session: session, spinning: false)
                    StatusLine(text: "Connecting to controls…", busy: true)
                case .failed(let message):
                    HeroView(session: session, spinning: false)
                    Module {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Couldn't reach the controls", systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.orange)
                            Text(message).font(.system(size: 11)).foregroundStyle(.secondary)
                            Button("Try Again") { manager.retry() }.controlSize(.small)
                        }
                    }
                case .closed:
                    DeviceListView(manager: manager)
                }
            } else {
                DeviceListView(manager: manager)
            }

            FooterView()
        }
        .padding(12)
        .frame(width: 340)
        .animation(.snappy(duration: 0.25), value: manager.session?.status)
        .onAppear {
            manager.refresh()
            manager.session?.driver.refresh()
        }
    }
}

// MARK: Header (like the macOS Bluetooth menu: name + switch)

struct HeaderView: View {
    let manager: DeviceManager

    var body: some View {
        let session = manager.session
        let current = manager.devices.first { $0.id == session?.address } ?? manager.devices.first
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text([session?.device.name, current?.name, session?.driver.modelName].compactMap { $0 }.first { !$0.isEmpty } ?? "BudsBar")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if manager.devices.count > 1 {
                        Menu {
                            ForEach(manager.devices) { buds in
                                Button {
                                    manager.connect(buds)
                                } label: {
                                    if buds.id == session?.address { Label(buds.name, systemImage: "checkmark") } else { Text(buds.name) }
                                }
                            }
                            Divider()
                            Button("Refresh Devices") { manager.refresh() }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("Switch earbuds")
                    }
                }

                Text(subtitle(session))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            Spacer()
            if let current {
                Toggle("", isOn: Binding(
                    get: { session != nil && session?.status != .closed || manager.connectingID == current.id },
                    set: { $0 ? manager.connect(current) : manager.disconnect(current) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .help("Connect or disconnect from this Mac")
            }
        }
    }

    private func subtitle(_ session: BudsSession?) -> String {
        guard let session else { return manager.devices.isEmpty ? "No earbuds paired" : "Not connected" }
        switch session.status {
        case .connected: return "Connected · \(session.driver.family.rawValue)"
        case .connecting: return "Connecting…"
        case .failed: return "Connected, controls unavailable"
        case .closed: return "Not connected"
        }
    }
}

// MARK: Hero (3D buds + battery)

struct HeroView: View {
    let session: BudsSession
    let spinning: Bool
    @AppStorage private var finishRaw: String

    init(session: BudsSession, spinning: Bool) {
        self.session = session
        self.spinning = spinning
        _finishRaw = AppStorage(wrappedValue: session.driver.defaultLook.finish.rawValue, "finish.\(session.address)")
    }

    var body: some View {
        let state = session.driver.state
        var look = session.driver.defaultLook
        look.finish = Finish(rawValue: finishRaw) ?? look.finish
        return VStack(spacing: 4) {
            BudsSceneView(look: look, spinning: spinning,
                          leftDimmed: state.wearLeft == .inCase,
                          rightDimmed: state.wearRight == .inCase,
                          caseCharging: state.chargingCase)
                .frame(height: 128)
                .help("Drag to turn")
            HStack(spacing: 0) {
                BatteryLabel(title: "Left", level: state.batteryLeft, charging: state.chargingLeft, detail: state.wearLeft.label)
                BatteryLabel(title: "Case", level: state.batteryCase, charging: state.chargingCase, detail: "")
                BatteryLabel(title: "Right", level: state.batteryRight, charging: state.chargingRight, detail: state.wearRight.label)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.quaternary.opacity(0.55))
        )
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
            HeroView(session: session, spinning: true)

            if !caps.noiseModes.isEmpty {
                Module(title: "Noise Control") {
                    HStack(spacing: 2) {
                        ForEach(caps.noiseModes) { mode in
                            CircleOption(title: mode.shortTitle, symbol: mode.macSymbol, selected: state.noiseMode == mode) {
                                driver.setNoiseMode(mode)
                            }
                        }
                    }
                    if state.noiseMode == .anc, !caps.ancLevels.isEmpty {
                        Picker("Strength", selection: Binding(get: { state.ancLevel ?? caps.ancLevels.last!.id },
                                                              set: { driver.setAncLevel($0) })) {
                            ForEach(caps.ancLevels) { Text($0.title).tag($0.id) }
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .font(.system(size: 11))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    if state.noiseMode == .ambient, caps.ambientVolumeMax > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "speaker.wave.1.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                            Slider(value: Binding(get: { Double(state.ambientVolume ?? 0) },
                                                  set: { driver.setAmbientVolume(Int($0.rounded())) }),
                                   in: 0...Double(caps.ambientVolumeMax), step: 1)
                                .controlSize(.small)
                            Image(systemName: "speaker.wave.3.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .animation(.snappy(duration: 0.22), value: state.noiseMode)
            }

            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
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
            .id(tab)
            .transition(.opacity)
        }
        .animation(.snappy(duration: 0.2), value: tab)
    }
}

struct StatusLine: View {
    let text: String
    var busy = false

    var body: some View {
        HStack(spacing: 6) {
            if busy { ProgressView().controlSize(.small) }
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

// MARK: Not connected

struct DeviceListView: View {
    let manager: DeviceManager

    var body: some View {
        if manager.devices.isEmpty {
            Module {
                VStack(spacing: 6) {
                    Image(systemName: "earbuds").font(.system(size: 28, weight: .light)).foregroundStyle(.secondary)
                    Text("No supported earbuds paired").font(.system(size: 13, weight: .semibold))
                    Text("Put your Galaxy Buds or Realme / OnePlus buds in pairing mode, then pair them in Bluetooth Settings.")
                        .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("Devices").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 6)
                ForEach(manager.devices) { buds in
                    DeviceRow(buds: buds, busy: manager.connectingID == buds.id) { manager.connect(buds) }
                }
            }
        }
    }
}

/// Bluetooth-menu style device row: round icon, name, status.
struct DeviceRow: View {
    let buds: PairedBuds
    let busy: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(buds.isConnected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(0.1)))
                    Image(systemName: "earbuds")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(buds.isConnected ? Color.white : Color.primary)
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(buds.name).font(.system(size: 13))
                    Text(busy ? "Connecting…" : buds.isConnected ? "Connected" : buds.family.rawValue)
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                if busy { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(hover.on ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
    }
}

// MARK: Footer (menu-style rows)

struct FooterView: View {
    var body: some View {
        VStack(spacing: 0) {
            Divider().padding(.bottom, 4)
            MenuRow(title: "Bluetooth Settings…") { openBluetoothSettings() }
            MenuRow(title: "Quit BudsBar", trailing: "⌘Q") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(.horizontal, -6)
    }
}

func openBluetoothSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
        NSWorkspace.shared.open(url)
    }
}
