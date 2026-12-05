import AppKit
import SwiftUI

/// Holds a setting change that needs a confirmation before it's sent.
final class PendingChange: ObservableObject {
    @Published var value: Bool?
}

struct SoundTab: View {
    let driver: BudsDriver
    @StateObject private var pendingHiRes = PendingChange()
    @ObservedObject private var mic = MicRouter.shared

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

            Module(title: "Microphone") {
                VStack(alignment: .leading, spacing: 6) {
                    Picker("Microphone", selection: $mic.choice) {
                        Text("Mac").tag(MicRouter.Choice.mac)
                        Text("Earbuds").tag(MicRouter.Choice.earbuds)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    Text(mic.choice == .mac
                         ? "Keeps music in full quality. Calls use the Mac's microphone."
                         : "Calls use the earbuds' mic. Audio drops to call quality while the mic is in use.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if caps.gameMode || caps.hiResAudio || caps.detectConversations || caps.sidetone || caps.volumeLimit || caps.autoPowerOff {
                Module(title: "Listening") {
                    VStack(spacing: 10) {
                        if caps.gameMode {
                            SwitchRow(title: "Game Mode", caption: "Lower latency for games and video",
                                      isOn: state.gameMode) { driver.setToggle(.gameMode, $0) }
                        }
                        if caps.hiResAudio {
                            SwitchRow(title: "Hi-Res Audio (phone only)",
                                      caption: "LDAC / LHDC for your phone. Macs play AAC, so quality here stays the same.",
                                      isOn: pendingHiRes.value ?? state.hiResAudio) { on in
                                // Switching codec makes the buds rebuild the Bluetooth audio stream, which pauses playback.
                                if AudioActivity.playingApps().isEmpty {
                                    driver.setToggle(.hiResAudio, on)
                                } else {
                                    pendingHiRes.value = on
                                }
                            }
                            if let pending = pendingHiRes.value {
                                ConfirmBox(
                                    message: "Changing this restarts the Bluetooth audio, so what's playing will pause and you'll need to press play again.",
                                    confirmTitle: pending ? "Turn On" : "Turn Off",
                                    onConfirm: {
                                        driver.setToggle(.hiResAudio, pending)
                                        pendingHiRes.value = nil
                                    },
                                    onCancel: { pendingHiRes.value = nil })
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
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
                        if caps.volumeLimit {
                            SwitchRow(title: "Volume Limiter", caption: "Caps the maximum volume to protect your hearing",
                                      isOn: state.volumeLimit) { driver.setToggle(.volumeLimit, $0) }
                        }
                        if caps.autoPowerOff {
                            SwitchRow(title: "Auto Power Off", caption: "Turn off after 30 minutes without audio",
                                      isOn: state.autoPowerOff) { driver.setToggle(.autoPowerOff, $0) }
                        }
                    }
                }
            }
        }
    }
}

struct ControlsTab: View {
    let driver: BudsDriver
    @Environment(\.budsTheme) private var theme
    @AppStorage("showRadar") private var showRadar = false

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
                        .tint(state.findingBuds ? .red : theme.accent)
                        .foregroundStyle(state.findingBuds ? Color.white : theme.onAccent)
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
                        if state.findingBuds || showRadar {
                            RadarView().transition(.opacity.combined(with: .scale(scale: 0.9)))
                        } else {
                            Button { showRadar = true } label: {
                                Label("Find by signal strength", systemImage: "dot.radiowaves.left.and.right").font(.system(size: 12))
                            }
                            .buttonStyle(.link)
                        }
                    }
                    .animation(.snappy, value: state.findingBuds)
                    .animation(.snappy, value: showRadar)
                }
            } else {
                // No ring command (e.g. headphones): the radar alone still helps find them.
                Module(title: "Find by Signal") {
                    VStack(alignment: .leading, spacing: 8) {
                        if showRadar {
                            RadarView()
                            Button("Done") { showRadar = false }.controlSize(.small).frame(maxWidth: .infinity)
                        } else {
                            Button { showRadar = true } label: {
                                Label("Show signal radar", systemImage: "dot.radiowaves.left.and.right").frame(maxWidth: .infinity)
                            }
                            .controlSize(.regular)
                        }
                    }
                    .animation(.snappy, value: showRadar)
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
            let current = driver.state.gestureActions[key]
            if current == nil { Text("—").tag(-1) }
            ForEach(actions) { Text($0.title).tag($0.id) }
            // The buds may report an action this app doesn't name yet; show it rather than a blank picker.
            if let current, !actions.contains(where: { $0.id == current }) {
                Text("Other (\(current))").tag(current)
            }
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
    @AppStorage("menuBarStyle") private var menuBarStyle: MenuBarStyle = .buds
    @AppStorage("connectAnimation") private var connectAnimation = true
    @AppStorage("smartBatteryAlerts") private var smartAlerts = true
    @AppStorage private var accentHex: String
    @AppStorage private var surfaceRaw: String
    @AppStorage("dailySummary") private var dailySummary = true
    @AppStorage("connectToast") private var connectToast = true
    @AppStorage("pairToast") private var pairToast = true
    @AppStorage("soundTheme") private var soundTheme = SoundTheme.soft.rawValue
    @AppStorage("soundVolume") private var soundVolume = 0.6
    @AppStorage("volumeWarning") private var volumeWarning = true
    @AppStorage("volumeWarningLimit") private var volumeWarningLimit = VolumeGuard.defaultLimit
    @AppStorage("noiseScene") private var noiseScene = true
    @AppStorage("sceneStyle") private var sceneStyle = SceneStyle.everyday.rawValue
    @AppStorage("seasonalScene") private var seasonalScene = "auto"
    @AppStorage private var finishRaw: String
    @AppStorage("palette") private var palette: PaletteChoice = .brand
    @AppStorage("glass") private var glass: GlassStyle = .frosted
    @AppStorage("appearance") private var appearance: AppearanceChoice = .system
    @AppStorage("autoSwitch") private var autoSwitch = false
    @AppStorage("autoRelease") private var autoRelease = AutoSwitcher.Release.fiveMinutes.rawValue
    @StateObject private var launchAtLogin = LaunchAtLoginModel()

    init(session: BudsSession) {
        self.session = session
        _finishRaw = AppStorage(wrappedValue: session.driver.defaultLook.finish.rawValue, "finish.\(session.address)")
        _accentHex = AppStorage(wrappedValue: "", "accent.\(session.address)")
        _surfaceRaw = AppStorage(wrappedValue: Surface.standard.rawValue, "surface.\(session.address)")
    }

    private var accentBinding: Binding<Color> {
        Binding(
            get: {
                guard let v = UInt32(accentHex, radix: 16) else { return Color.accentColor }
                return Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
            },
            set: { c in
                guard let n = NSColor(c).usingColorSpace(.sRGB) else { return }
                let v = UInt32(n.redComponent * 255) << 16 | UInt32(n.greenComponent * 255) << 8 | UInt32(n.blueComponent * 255)
                accentHex = String(format: "%06X", v)
            })
    }

    var body: some View {
        let driver = session.driver
        let state = driver.state
        let caps = driver.capabilities
        VStack(spacing: 10) {
            MacDevicesModule(excluding: session.address)

            if caps.linkedDevices, !state.linkedDevices.isEmpty {
                Module(title: "Connected Devices") {
                    VStack(spacing: 6) {
                        ForEach(state.linkedDevices) { LinkedDeviceRow(device: $0) }
                    }
                }
            }

            Module(title: "Connection") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Send to Phone").font(.system(size: 13))
                            Text("Disconnect from this Mac so your phone takes the buds back").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button { Commands.sendToPhone() } label: { Image(systemName: "iphone.and.arrow.forward") }
                            .controlSize(.small)
                    }
                    SwitchRow(title: "Auto Switch to Mac",
                              caption: AudioActivity.supported ? "Connect here when something starts playing on this Mac"
                                                               : "Needs macOS 14.2 or later",
                              isOn: autoSwitch && AudioActivity.supported) { autoSwitch = $0 }
                    if autoSwitch, AudioActivity.supported {
                        HStack {
                            Text("Hand back after quiet").font(.system(size: 12))
                            Spacer()
                            Picker("", selection: $autoRelease) {
                                ForEach(AutoSwitcher.Release.allCases) { Text($0.title).tag($0.rawValue) }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                            .fixedSize()
                        }
                        if driver.family == .samsung {
                            Text("Samsung's own Auto Switch only works between Galaxy devices on one Samsung account. This is HaloBar's version for your Mac.")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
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

            BatteryHistoryModule(headphones: driver.isHeadphones)

            ShortcutsModule()

            Module(title: "Appearance") {
                VStack(alignment: .leading, spacing: 10) {
                    LabeledPicker(title: "Theme") {
                        Picker("", selection: $palette) {
                            ForEach(PaletteChoice.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    LabeledPicker(title: "Material") {
                        Picker("", selection: $glass) {
                            ForEach(GlassStyle.allCases) { g in
                                Text(g.title).tag(g).disabled(g == .liquid && !GlassStyle.liquidAvailable)
                            }
                        }
                    }
                    LabeledPicker(title: "Mode") {
                        Picker("", selection: $appearance) {
                            ForEach(AppearanceChoice.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    if palette == .brand {
                        HStack {
                            Text("Accent colour").font(.system(size: 12))
                            Spacer()
                            if !accentHex.isEmpty {
                                Button("Brand") { accentHex = "" }.controlSize(.small)
                            }
                            ColorPicker("", selection: accentBinding, supportsOpacity: false).labelsHidden()
                        }
                    }
                    HStack {
                        Text("Scene style").font(.system(size: 12))
                        Spacer()
                        Picker("", selection: $sceneStyle) {
                            ForEach(SceneStyle.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                        .labelsHidden().pickerStyle(.menu).controlSize(.small).fixedSize()
                    }
                    HStack {
                        Text("Seasonal touches").font(.system(size: 12))
                        Spacer()
                        Picker("", selection: $seasonalScene) {
                            Text("Auto (\(Season.on(.now).title))").tag("auto")
                            Text("Off").tag(Season.none.rawValue)
                            Divider()
                            ForEach(Season.allCases.filter { $0 != .none }) { Text($0.title).tag($0.rawValue) }
                        }
                        .labelsHidden().pickerStyle(.menu).controlSize(.small).fixedSize()
                    }
                    HStack {
                        Text("Menu bar icon").font(.system(size: 12))
                        Spacer()
                        Picker("", selection: $menuBarStyle) {
                            ForEach(MenuBarStyle.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden().pickerStyle(.menu).controlSize(.small).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(driver.isHeadphones ? "Headphones colour" : "Buds colour").font(.system(size: 12))
                        FinishPicker(selection: Finish(rawValue: finishRaw) ?? driver.defaultLook.finish) { finishRaw = $0.rawValue }
                    }
                    HStack {
                        Text("Surface").font(.system(size: 12))
                        Spacer()
                        Picker("", selection: $surfaceRaw) {
                            ForEach(Surface.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                        .labelsHidden().pickerStyle(.menu).controlSize(.small).fixedSize()
                    }
                }
            }

            Module(title: "About") {
                VStack(spacing: 4) {
                    InfoRow(title: "Model", value: driver.modelName)
                    InfoRow(title: "Address", value: session.address)
                    if let fw = state.firmware { InfoRow(title: "Firmware", value: fw) }
                    Button {
                        ModelReport.open(session)
                    } label: {
                        Label("Report how this model works", systemImage: "checkmark.bubble")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.link)
                    .padding(.top, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Module(title: "HaloBar") {
                VStack(spacing: 10) {
                    SwitchRow(title: "Open at Login", isOn: launchAtLogin.isOn) { launchAtLogin.set($0) }
                    HStack {
                        Button("Troubleshoot…") { StatusBarController.shared?.close(); Troubleshooter.show() }
                        Button("Feature Tour") { Tour.show(pages: Tour.welcome, kind: .welcome) }
                        Button("What's New") {
                            Tour.show(pages: Tour.releases.last?.pages ?? [], kind: .whatsNew)
                        }
                        Spacer()
                    }
                    .controlSize(.small)
                    SwitchRow(title: "Battery in Menu Bar", isOn: showPercent) { showPercent = $0 }
                    SwitchRow(title: "Low Battery Alerts", isOn: lowBatteryAlerts) { lowBatteryAlerts = $0 }
                    SwitchRow(title: "Smart Battery Alerts", caption: "Fully charged, and a reminder to charge the case in the evening",
                              isOn: smartAlerts) { smartAlerts = $0 }
                    SwitchRow(title: "Daily Summary", caption: "In the evening: how long you listened and how much with Noise Cancelling",
                              isOn: dailySummary) { dailySummary = $0 }
                    SwitchRow(title: "Listening Scene", caption: "An animated scene above your buds: listening, and charging",
                              isOn: noiseScene) { noiseScene = $0 }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Sounds").font(.system(size: 13))
                                Text(SoundTheme(rawValue: soundTheme)?.caption ?? "")
                                    .font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("Sounds", selection: $soundTheme) {
                                ForEach(SoundTheme.allCases) { Text($0.title).tag($0.rawValue) }
                            }
                            .labelsHidden()
                            .fixedSize()
                            .onChange(of: soundTheme) { _, new in SoundThemes.play(.connect, theme: SoundTheme(rawValue: new)) }
                        }
                        if soundTheme != SoundTheme.off.rawValue {
                            HStack(spacing: 6) {
                                ForEach(SoundEvent.allCases) { e in
                                    Button { SoundThemes.play(e) } label: {
                                        Label(e.title, systemImage: "play.fill").font(.system(size: 10))
                                    }
                                    .controlSize(.small)
                                }
                            }
                            HStack(spacing: 6) {
                                Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                                Slider(value: $soundVolume, in: 0.1...1).controlSize(.small)
                                Image(systemName: "speaker.wave.3.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    SwitchRow(title: "Connect Pop-up", caption: "A pop-up at the top of the screen when your buds connect",
                              isOn: connectToast) { connectToast = $0 }
                    SwitchRow(title: "Loud Volume Warning", caption: "A pop-up when the buds' volume goes above \(volumeWarningLimit)%",
                              isOn: volumeWarning) { volumeWarning = $0 }
                    if volumeWarning {
                        Picker("Warn above", selection: $volumeWarningLimit) {
                            ForEach([50, 60, 70, 80], id: \.self) { Text("\($0)%").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .font(.system(size: 12))
                    }
                    SwitchRow(title: "Pairing Pop-up", caption: "Offers to pair supported buds when their case is in pairing mode nearby",
                              isOn: pairToast) { pairToast = $0 }
                    SwitchRow(title: "Connect Animation", caption: "Buds fly out of the case when they connect",
                              isOn: connectAnimation) { connectAnimation = $0 }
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

/// Label on the left, segmented picker filling the rest.
struct LabeledPicker<P: View>: View {
    let title: String
    @ViewBuilder var picker: P
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12)).frame(width: 62, alignment: .leading)
            picker.labelsHidden().pickerStyle(.segmented).controlSize(.small)
        }
    }
}

/// One remembered phone/computer in the buds' multipoint list.
struct LinkedDeviceRow: View {
    let device: LinkedDevice
    @Environment(\.budsTheme) private var theme

    private var symbol: String {
        let n = device.name.lowercased()
        if device.isThisMac || n.contains("mac") || n.contains("book") || n.contains("pc") || n.contains("laptop") {
            return "laptopcomputer"
        }
        if n.contains("tab") || n.contains("ipad") || n.contains("pad") { return "ipad" }
        if n.contains("tv") { return "tv" }
        return "iphone"
    }

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(device.connected ? AnyShapeStyle(theme.accent) : AnyShapeStyle(theme.control))
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(device.connected ? theme.onAccent : Color.secondary)
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(device.name).font(.system(size: 12)).lineLimit(1)
                    if device.isThisMac {
                        Text("This Mac")
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(theme.control))
                    }
                }
                Text(device.active ? "Playing" : device.connected ? "Connected" : "Not connected")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            if device.active {
                Image(systemName: "waveform").font(.system(size: 11)).foregroundStyle(theme.accent)
                    .symbolEffect(.variableColor.iterative, isActive: true)
            }
        }
    }
}

/// Inline confirmation shown under a setting that would interrupt playback.
struct ConfirmBox: View {
    let message: String
    let confirmTitle: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @Environment(\.budsTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "pause.circle")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).controlSize(.small)
                Button(confirmTitle, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(theme.onAccent)
                    .controlSize(.small)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.control))
    }
}
