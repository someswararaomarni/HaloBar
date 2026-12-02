import AppKit
import SwiftUI

struct SoundTab: View {
    let driver: BudsDriver

    var body: some View {
        let state = driver.state
        let caps = driver.capabilities
        VStack(spacing: 10) {
            if !caps.eqPresets.isEmpty {
                Card(title: "Equalizer") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(caps.eqPresets) { p in
                            Chip(title: p.title, symbol: p.symbol, selected: state.eqPreset == p.id) {
                                driver.setEqualizer(p.id)
                            }
                        }
                    }
                }
            }

            let hasToggles = caps.gameMode || caps.hiResAudio || caps.detectConversations || caps.sidetone
            if hasToggles {
                Card(title: "Listening") {
                    VStack(spacing: 10) {
                        if caps.gameMode {
                            ToggleRow(title: "Game mode", caption: "Lower latency for games and video",
                                      symbol: "gamecontroller", isOn: state.gameMode) { driver.setToggle(.gameMode, $0) }
                        }
                        if caps.hiResAudio {
                            ToggleRow(title: "Hi-Res audio", caption: "Uses LDAC/LHDC when the source supports it",
                                      symbol: "waveform.badge.plus", isOn: state.hiResAudio) { driver.setToggle(.hiResAudio, $0) }
                        }
                        if caps.detectConversations {
                            ToggleRow(title: "Voice detect", caption: "Switch to ambient when you start talking",
                                      symbol: "person.wave.2", isOn: state.detectConversations) { driver.setToggle(.detectConversations, $0) }
                            if state.detectConversations == true {
                                LabeledRow(title: "Back after") {
                                    SegmentedPills(options: [(0, "5 s"), (1, "10 s"), (2, "15 s")],
                                                   selection: state.detectConversationsDuration) {
                                        driver.setConversationDuration($0)
                                    }
                                }
                            }
                        }
                        if caps.sidetone {
                            ToggleRow(title: "Hear yourself on calls", caption: "Ambient sound during calls",
                                      symbol: "phone", isOn: state.sidetone) { driver.setToggle(.sidetone, $0) }
                        }
                    }
                }
            }
        }
    }
}

struct ControlsTab: View {
    let driver: BudsDriver

    var body: some View {
        let state = driver.state
        let caps = driver.capabilities
        VStack(spacing: 10) {
            if !caps.gestures.isEmpty {
                Card(title: "Touch controls") {
                    VStack(spacing: 8) {
                        if caps.touchLock {
                            ToggleRow(title: "Lock touch controls", symbol: "lock",
                                      isOn: state.touchLocked) { driver.setTouchLock($0) }
                            Divider()
                        }
                        ForEach(caps.gestures) { gesture in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(gesture.title).font(.system(size: 11, weight: .medium))
                                HStack(spacing: 8) {
                                    ForEach(Side.allCases) { side in
                                        GesturePicker(driver: driver, key: GestureKey(side: side, gesture: gesture))
                                    }
                                }
                            }
                        }
                        if caps.outsideDoubleTap {
                            Divider()
                            ToggleRow(title: "Double tap edge for volume", symbol: "speaker.wave.2",
                                      isOn: state.outsideDoubleTap) { driver.setToggle(.outsideDoubleTap, $0) }
                        }
                    }
                    .disabled(state.touchLocked == true && caps.touchLock)
                }
            }

            if caps.findBuds {
                Card(title: "Find my earbuds") {
                    VStack(spacing: 10) {
                        Button {
                            driver.setFindBuds(!state.findingBuds)
                        } label: {
                            HStack {
                                Image(systemName: state.findingBuds ? "stop.fill" : "speaker.wave.3.fill")
                                Text(state.findingBuds ? "Stop ringing" : "Ring earbuds")
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(state.findingBuds ? AnyShapeStyle(Color.red.gradient) : AnyShapeStyle(LinearGradient.buds))
                            )
                        }
                        .buttonStyle(.plain)

                        if state.findingBuds, caps.muteWhileFinding {
                            HStack(spacing: 6) {
                                Chip(title: state.mutedLeft ? "Left muted" : "Mute left", symbol: "speaker.slash",
                                     selected: state.mutedLeft) { driver.setMute(.left, muted: !state.mutedLeft) }
                                Chip(title: state.mutedRight ? "Right muted" : "Mute right", symbol: "speaker.slash",
                                     selected: state.mutedRight) { driver.setMute(.right, muted: !state.mutedRight) }
                            }
                        }
                        Text("Take the earbuds out of your ears first — the sound is loud.")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct GesturePicker: View {
    let driver: BudsDriver
    let key: GestureKey

    var body: some View {
        let actions = driver.capabilities.gestureActions
        let current = driver.state.gestureActions[key]
        Menu {
            ForEach(actions) { a in
                Button {
                    driver.setGesture(key, action: a.id)
                } label: {
                    if a.id == current { Label(a.title, systemImage: "checkmark") } else { Text(a.title) }
                }
            }
        } label: {
            HStack {
                Text(key.side == .left ? "L" : "R")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(LinearGradient.buds))
                Text(actions.first { $0.id == current }?.title ?? "Not set")
                    .font(.system(size: 11))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(maxWidth: .infinity)
    }
}

struct DeviceTab: View {
    let session: BudsSession
    @AppStorage("showPercent") private var showPercent = true
    @AppStorage("lowBatteryAlerts") private var lowBatteryAlerts = true
    @AppStorage("showLog") private var showLog = false
    @StateObject private var launchAtLogin = LaunchAtLoginModel()

    var body: some View {
        let driver = session.driver
        let state = driver.state
        let caps = driver.capabilities
        VStack(spacing: 10) {
            if caps.seamlessConnection || caps.multipoint {
                Card(title: "Connection") {
                    VStack(spacing: 10) {
                        if caps.seamlessConnection {
                            ToggleRow(title: "Seamless switching", caption: "Auto-switch between your Samsung devices",
                                      symbol: "arrow.triangle.swap", isOn: state.seamlessConnection) {
                                driver.setToggle(.seamlessConnection, $0)
                            }
                        }
                        if caps.multipoint {
                            ToggleRow(title: "Dual-device connection", caption: "Stay connected to your phone and Mac",
                                      symbol: "laptopcomputer.and.iphone", isOn: state.multipoint) {
                                driver.setToggle(.multipoint, $0)
                            }
                        }
                    }
                }
            }

            Card(title: "About") {
                VStack(spacing: 5) {
                    InfoRow(title: "Model", value: driver.modelName)
                    InfoRow(title: "Address", value: session.address)
                    if let fw = state.firmware { InfoRow(title: "Firmware", value: fw) }
                }
            }

            Card(title: "App") {
                VStack(spacing: 10) {
                    ToggleRow(title: "Launch at login", symbol: "power", isOn: launchAtLogin.isOn) { launchAtLogin.set($0) }
                    ToggleRow(title: "Battery % in menu bar", symbol: "menubar.rectangle", isOn: showPercent) { showPercent = $0 }
                    ToggleRow(title: "Low battery alerts", symbol: "bell.badge", isOn: lowBatteryAlerts) { lowBatteryAlerts = $0 }
                    Divider()
                    DisclosureGroup(isExpanded: $showLog) {
                        VStack(alignment: .leading, spacing: 6) {
                            ScrollView {
                                Text(session.logLines.suffix(120).joined(separator: "\n"))
                                    .font(.system(size: 9, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                            .frame(height: 120)
                            Button("Copy log") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(session.logLines.joined(separator: "\n"), forType: .string)
                            }
                            .controlSize(.small)
                        }
                    } label: {
                        Text("Diagnostics").font(.system(size: 12))
                    }
                }
            }
        }
    }
}
