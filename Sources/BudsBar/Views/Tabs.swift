import AppKit
import SwiftUI

struct SoundTab: View {
    let driver: BudsDriver

    var body: some View {
        let state = driver.state
        let caps = driver.capabilities
        VStack(spacing: 10) {
            if !caps.eqPresets.isEmpty {
                Module(title: "Equalizer") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(caps.eqPresets) { p in
                            OptionChip(title: p.title, selected: state.eqPreset == p.id) { driver.setEqualizer(p.id) }
                        }
                    }
                }
            }

            if caps.gameMode || caps.hiResAudio || caps.detectConversations || caps.sidetone {
                Module(title: "Listening") {
                    VStack(spacing: 10) {
                        if caps.gameMode {
                            SwitchRow(title: "Game Mode", caption: "Lower latency for games and video",
                                      isOn: state.gameMode) { driver.setToggle(.gameMode, $0) }
                        }
                        if caps.hiResAudio {
                            SwitchRow(title: "Hi-Res Audio", caption: "LDAC / LHDC when the source supports it",
                                      isOn: state.hiResAudio) { driver.setToggle(.hiResAudio, $0) }
                        }
                        if caps.detectConversations {
                            SwitchRow(title: "Voice Detect", caption: "Switch to Transparency when you speak",
                                      isOn: state.detectConversations) { driver.setToggle(.detectConversations, $0) }
                            if state.detectConversations == true {
                                Picker("Return after", selection: Binding(get: { state.detectConversationsDuration ?? 1 },
                                                                          set: { driver.setConversationDuration($0) })) {
                                    Text("5 s").tag(0)
                                    Text("10 s").tag(1)
                                    Text("15 s").tag(2)
                                }
                                .pickerStyle(.segmented)
                                .controlSize(.small)
                                .font(.system(size: 12))
                            }
                        }
                        if caps.sidetone {
                            SwitchRow(title: "Hear Yourself on Calls", caption: "Ambient sound during calls",
                                      isOn: state.sidetone) { driver.setToggle(.sidetone, $0) }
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
                Module(title: "Touch Controls") {
                    VStack(spacing: 8) {
                        if caps.touchLock {
                            SwitchRow(title: "Lock Touch Controls", isOn: state.touchLocked) { driver.setTouchLock($0) }
                        }
                        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
                            GridRow {
                                Text("")
                                Text("Left").font(.system(size: 11)).foregroundStyle(.secondary)
                                Text("Right").font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            ForEach(caps.gestures) { gesture in
                                GridRow {
                                    Text(gesture.title).font(.system(size: 12))
                                    GesturePicker(driver: driver, key: GestureKey(side: .left, gesture: gesture))
                                    GesturePicker(driver: driver, key: GestureKey(side: .right, gesture: gesture))
                                }
                            }
                        }
                        .disabled(state.touchLocked == true && caps.touchLock)
                        .opacity(state.touchLocked == true && caps.touchLock ? 0.5 : 1)
                        if caps.outsideDoubleTap {
                            SwitchRow(title: "Double Tap Edge for Volume", isOn: state.outsideDoubleTap) {
                                driver.setToggle(.outsideDoubleTap, $0)
                            }
                        }
                    }
                }
            }

            if caps.findBuds {
                Module(title: "Find My Earbuds") {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            driver.setFindBuds(!state.findingBuds)
                        } label: {
                            Label(state.findingBuds ? "Stop Sound" : "Play Sound",
                                  systemImage: state.findingBuds ? "stop.fill" : "speaker.wave.3.fill")
                                .frame(maxWidth: .infinity)
                                .symbolEffect(.variableColor.iterative, isActive: state.findingBuds)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(state.findingBuds ? .red : .accentColor)
                        .controlSize(.regular)

                        if state.findingBuds, caps.muteWhileFinding {
                            HStack {
                                Toggle("Mute Left", isOn: Binding(get: { state.mutedLeft }, set: { driver.setMute(.left, muted: $0) }))
                                Spacer()
                                Toggle("Mute Right", isOn: Binding(get: { state.mutedRight }, set: { driver.setMute(.right, muted: $0) }))
                            }
                            .toggleStyle(.checkbox)
                            .font(.system(size: 12))
                        }
                        Text("Take the earbuds out of your ears first. The sound is loud.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// Native pop-up button for one side's gesture action.
struct GesturePicker: View {
    let driver: BudsDriver
    let key: GestureKey

    var body: some View {
        let actions = driver.capabilities.gestureActions
        Picker("", selection: Binding(get: { driver.state.gestureActions[key] ?? -1 },
                                      set: { driver.setGesture(key, action: $0) })) {
            if driver.state.gestureActions[key] == nil { Text("—").tag(-1) }
            ForEach(actions) { Text($0.title).tag($0.id) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .controlSize(.small)
        .frame(maxWidth: .infinity)
    }
}

struct DeviceTab: View {
    let session: BudsSession
    @AppStorage("showPercent") private var showPercent = true
    @AppStorage("lowBatteryAlerts") private var lowBatteryAlerts = true
    @AppStorage("showLog") private var showLog = false
    @AppStorage private var finishRaw: String
    @StateObject private var launchAtLogin = LaunchAtLoginModel()

    init(session: BudsSession) {
        self.session = session
        _finishRaw = AppStorage(wrappedValue: session.driver.defaultLook.finish.rawValue, "finish.\(session.address)")
    }

    var body: some View {
        let driver = session.driver
        let state = driver.state
        let caps = driver.capabilities
        VStack(spacing: 10) {
            Module(title: "Appearance") {
                HStack {
                    Text("Colour").font(.system(size: 13))
                    Spacer()
                    FinishPicker(selection: Finish(rawValue: finishRaw) ?? driver.defaultLook.finish) { finishRaw = $0.rawValue }
                }
            }

            if caps.seamlessConnection || caps.multipoint {
                Module(title: "Connection") {
                    VStack(spacing: 10) {
                        if caps.seamlessConnection {
                            SwitchRow(title: "Seamless Switching", caption: "Auto-switch between your Samsung devices",
                                      isOn: state.seamlessConnection) { driver.setToggle(.seamlessConnection, $0) }
                        }
                        if caps.multipoint {
                            SwitchRow(title: "Dual-Device Connection", caption: "Stay connected to your phone and Mac",
                                      isOn: state.multipoint) { driver.setToggle(.multipoint, $0) }
                        }
                    }
                }
            }

            Module(title: "About") {
                VStack(spacing: 4) {
                    InfoRow(title: "Model", value: driver.modelName)
                    InfoRow(title: "Address", value: session.address)
                    if let fw = state.firmware { InfoRow(title: "Firmware", value: fw) }
                }
            }

            Module(title: "BudsBar") {
                VStack(spacing: 10) {
                    SwitchRow(title: "Open at Login", isOn: launchAtLogin.isOn) { launchAtLogin.set($0) }
                    SwitchRow(title: "Battery in Menu Bar", isOn: showPercent) { showPercent = $0 }
                    SwitchRow(title: "Low Battery Alerts", isOn: lowBatteryAlerts) { lowBatteryAlerts = $0 }
                    DisclosureGroup(isExpanded: $showLog) {
                        VStack(alignment: .leading, spacing: 6) {
                            ScrollView {
                                Text(session.logLines.suffix(120).joined(separator: "\n"))
                                    .font(.system(size: 9, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                            .frame(height: 110)
                            Button("Copy Log") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(session.logLines.joined(separator: "\n"), forType: .string)
                            }
                            .controlSize(.small)
                        }
                    } label: {
                        Text("Diagnostics").font(.system(size: 13))
                    }
                }
            }
        }
    }
}
