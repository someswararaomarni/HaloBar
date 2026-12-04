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
    @AppStorage("palette") private var palette: PaletteChoice = .brand
    @AppStorage("glass") private var glass: GlassStyle = .frosted

    private var theme: BudsTheme {
        let family = manager.session?.driver.family ?? manager.devices.first?.family
        let name = manager.session?.driver.modelName ?? manager.devices.first?.name
        let address = manager.session?.address ?? manager.devices.first?.id
        return BudsTheme.make(brand: ThemeBrand.of(family: family, name: name), palette: palette, glass: glass,
                              custom: AccentColors.custom(for: address))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HeaderView(manager: manager)

            if let release = Updater.shared.available {
                UpdateBanner(updater: Updater.shared, release: release)
            }

            if let session = manager.session, session.status != .closed {
                switch session.status {
                case .connected:
                    ConnectedView(session: session, tab: $tab)
                        .transition(.opacity)
                case .connecting:
                    HeroView(driver: session.driver, address: session.address, state: session.driver.state, spinning: false) {
                        StatusLine(text: "Connecting to controls…", busy: true)
                    }
                case .failed(let message):
                    HeroView(driver: session.driver, address: session.address, state: nil, spinning: false, faded: true) {
                        VStack(spacing: 6) {
                            Label("Couldn't reach the controls", systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.orange)
                            Text(message).font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            HStack {
                                Button("Try Again") { manager.retry() }
                                Button("Troubleshoot…") { StatusBarController.shared?.close(); Troubleshooter.show() }
                            }
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 12)
                    }
                case .closed:
                    EmptyView()
                }
            } else {
                DisconnectedView(manager: manager)
            }

            FooterView()
        }
        .padding(12)
        .environment(\.budsTheme, theme)
        .tint(theme.accent)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { g in Color.clear.preference(key: ContentHeightKey.self, value: g.size.height) })
        .onPreferenceChange(ContentHeightKey.self) { h in
            DispatchQueue.main.async { PanelMetrics.shared.total = h; PanelSizing.onHeight?(h) }
        }
        .onPreferenceChange(TabHeightKey.self) { h in
            DispatchQueue.main.async { PanelMetrics.shared.tab = h }
        }
        .animation(.snappy(duration: 0.25), value: manager.session?.status)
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
                    Text([session?.device.name, session?.driver.modelName, current?.name].compactMap { $0 }.first { !$0.isEmpty } ?? "HaloBar")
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
            CloseButton()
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

struct HeroView<Bottom: View>: View {
    let driver: BudsDriver
    let state: BudsState?
    let spinning: Bool
    let faded: Bool
    let bottom: Bottom
    @AppStorage private var finishRaw: String
    @AppStorage private var surfaceRaw: String
    @AppStorage("noiseScene") private var noiseScene = true
    @AppStorage("sceneStyle") private var sceneStyle = SceneStyle.everyday.rawValue

    init(driver: BudsDriver, address: String, state: BudsState?, spinning: Bool, faded: Bool = false,
         @ViewBuilder bottom: () -> Bottom) {
        self.driver = driver
        self.state = state
        self.spinning = spinning
        self.faded = faded
        self.bottom = bottom()
        _finishRaw = AppStorage(wrappedValue: driver.defaultLook.finish.rawValue, "finish.\(address)")
        _surfaceRaw = AppStorage(wrappedValue: Surface.standard.rawValue, "surface.\(address)")
    }

    var body: some View {
        var look = driver.defaultLook
        look.finish = Finish(rawValue: finishRaw) ?? look.finish
        look.surface = Surface(rawValue: surfaceRaw) ?? .standard
        return VStack(spacing: 4) {
            if noiseScene, let state, !faded, !driver.isHeadphones {
                Group {
                    if SceneStyle(rawValue: sceneStyle) == .thunder {
                        ThunderScene(state: state, mode: state.noiseMode, animating: spinning)
                    } else {
                        HeroScene(state: state, mode: state.noiseMode, animating: spinning)
                    }
                }
                .padding(.horizontal, 8)
            }
            BudsSceneView(look: look, spinning: spinning, connected: state != nil && !faded,
                          caseCharging: state?.chargingCase ?? false,
                          live: Buds3D.LiveState(left: state?.wearLeft ?? .unknown, right: state?.wearRight ?? .unknown,
                                                 chargingLeft: state?.chargingLeft ?? false, chargingRight: state?.chargingRight ?? false))
                .frame(height: noiseScene && state != nil && !faded && !driver.isHeadphones ? (PanelMetrics.compact ? 78 : 100) : 128)
                .saturation(faded ? 0.2 : 1)
                .opacity(faded ? 0.55 : 1)
                .help("Drag to turn")
            bottom
                .frame(minHeight: 50)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(CardBackground())
        .animation(.snappy(duration: 0.25), value: faded)
    }
}

extension HeroView where Bottom == BatteryRow {
    /// Hero with the standard left / case / right battery row.
    init(driver: BudsDriver, address: String, state: BudsState, spinning: Bool) {
        self.init(driver: driver, address: address, state: state, spinning: spinning) {
            BatteryRow(state: state, headphones: driver.isHeadphones, forecast: true)
        }
    }
}

struct BatteryRow: View {
    let state: BudsState
    var headphones = false
    var forecast = false
    var body: some View {
        VStack(spacing: 6) {
            levels
            if forecast, let until = BatteryHistory.shared.forecast(state) {
                Label("Lasts until about \(until.formatted(date: .omitted, time: .shortened))", systemImage: "hourglass")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder private var levels: some View {
        if headphones {
            // A headset has one battery; it's reported in the left slot.
            BatteryLabel(title: "Headset", level: state.batteryLeft ?? state.batteryRight,
                         charging: state.chargingLeft || state.chargingRight, detail: "")
        } else {
        HStack(spacing: 0) {
            BatteryLabel(title: "Left", level: state.batteryLeft, charging: state.chargingLeft, detail: state.wearLeft.label)
            BatteryLabel(title: "Case", level: state.batteryCase, charging: state.chargingCase, detail: "")
            BatteryLabel(title: "Right", level: state.batteryRight, charging: state.chargingRight, detail: state.wearRight.label)
        }
        }
    }
}

// MARK: Disconnected

struct DisconnectedView: View {
    let manager: DeviceManager
    @Environment(\.budsTheme) private var theme

    var body: some View {
        if let primary = manager.devices.first, let driver = DeviceManager.driver(for: primary.device) {
            let busy = manager.connectingID == primary.id
            VStack(spacing: 10) {
                HeroView(driver: driver, address: primary.id, state: nil, spinning: false, faded: !busy) {
                    VStack(spacing: 6) {
                        if busy {
                            Text("Connecting to this Mac…").font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        Button {
                            manager.connect(primary)
                        } label: {
                            HStack(spacing: 6) {
                                if busy { ProgressView().controlSize(.small) }
                                Text(busy ? "Connecting" : "Connect")
                            }
                            .frame(minWidth: 120)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .foregroundStyle(theme.onAccent)
                        .disabled(busy)
                    }
                }
                let others = manager.devices.dropFirst()
                if !others.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Other Devices").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 6)
                        ForEach(Array(others)) { buds in
                            DeviceRow(buds: buds, busy: manager.connectingID == buds.id) { manager.connect(buds) }
                        }
                    }
                }
                MacDevicesModule(hideWhenEmpty: true)
                Button("Having trouble connecting?") { StatusBarController.shared?.close(); Troubleshooter.show() }
                    .buttonStyle(.link).font(.system(size: 11.5))
            }
        } else {
            Module {
                VStack(spacing: 6) {
                    Image(systemName: "earbuds").font(.system(size: 28, weight: .light)).foregroundStyle(.secondary)
                    Text("No supported earbuds paired").font(.system(size: 13, weight: .semibold))
                    Text("Put your Galaxy Buds or Realme / OnePlus buds in pairing mode, then pair them in Bluetooth Settings.")
                        .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Open Bluetooth Settings") { openBluetoothSettings() }.controlSize(.small).padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
        }
    }
}

// MARK: Connected

struct ConnectedView: View {
    let session: BudsSession
    @Binding var tab: Tab

    @ObservedObject private var metrics = PanelMetrics.shared

    /// Room left for the tab content after everything else in the panel (measured), on this screen.
    var tabMaxHeight: CGFloat {
        max(PanelMetrics.compact ? 150 : 200, PanelMetrics.available - metrics.chrome)
    }

    var body: some View {
        let driver = session.driver
        let state = driver.state
        let caps = driver.capabilities

        VStack(spacing: 10) {
            HeroView(driver: driver, address: session.address, state: state, spinning: DeviceManager.shared.panelVisible)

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

            if driver.family == .noise || driver.family == .pixel || (driver.family == .jbl && caps.noiseModes.isEmpty) {
                // No vendor controls yet: explain, offer diagnostics, then the general settings.
                ScrollView {
                    VStack(spacing: 10) {
                        LimitedSupportCard(session: session)
                        DeviceTab(session: session)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: tabMaxHeight)
                .background(GeometryReader { g in Color.clear.preference(key: TabHeightKey.self, value: g.size.height) })
            } else {
                Picker("", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                // Tab content scrolls only if it wouldn't fit under the menu bar on this screen.
                ScrollView {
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
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.automatic)
                .frame(maxHeight: tabMaxHeight)
                .background(GeometryReader { g in Color.clear.preference(key: TabHeightKey.self, value: g.size.height) })
            }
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

/// Bluetooth-menu style device row: round icon, name, status.
struct DeviceRow: View {
    @Environment(\.budsTheme) private var theme
    let buds: PairedBuds
    let busy: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(buds.isConnected ? AnyShapeStyle(theme.accent) : AnyShapeStyle(theme.control))
                    Image(systemName: "earbuds")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(buds.isConnected ? theme.onAccent : Color.primary)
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
            MenuRow(title: "About HaloBar") { showAbout() }
            MenuRow(title: "Check for Updates…", trailing: Updater.shared.manualStatus ?? "v\(Updater.currentVersion)") { Updater.shared.check(manual: true) }
            MenuRow(title: "Quit HaloBar", trailing: "⌘Q") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(.horizontal, -6)
    }
}

/// Standard macOS About window with a short description, supported brands, links and notes.
func showAbout() {
    let repo = "https://github.com/\(Updater.repo)"
    let body = NSMutableAttributedString()
    let center = NSMutableParagraphStyle()
    center.alignment = .center
    center.paragraphSpacing = 6
    func add(_ text: String, bold: Bool = false, link: String? = nil, secondary: Bool = false) {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: bold ? NSFont.boldSystemFont(ofSize: 11) : NSFont.systemFont(ofSize: 11),
            .foregroundColor: secondary ? NSColor.secondaryLabelColor : NSColor.labelColor,
            .paragraphStyle: center,
        ]
        if let link, let url = URL(string: link) { attrs[.link] = url }
        body.append(NSAttributedString(string: text, attributes: attrs))
    }
    add("Phone-app controls for your earbuds and headphones, in the Mac menu bar: battery, noise control, EQ, touch controls, find my buds and Auto Switch to Mac.\n")
    add("Supported brands\n", bold: true)
    add("Samsung Galaxy · Realme · OnePlus · OPPO · Sony · Soundcore · Nothing / CMF · Huawei / Honor · Xiaomi / Redmi · JBL · Google Pixel · Noise (early)\n")
    add("Good to know\n", bold: true)
    add("Only the features your model supports are shown. Settings are written to your buds, so they also apply on your phone. Everything runs locally over Bluetooth; HaloBar collects no data and only goes online to check GitHub for updates.\n", secondary: true)
    add(Updater.shared.installedWithBrew ? "Installed with Homebrew · " : "Installed directly · ", secondary: true)
    add("Diagnostics log: ~/Library/Logs/HaloBar.log\n", secondary: true)
    add("GitHub", link: repo)
    add("  ·  ")
    add("Release notes", link: repo + "/releases")
    add("  ·  ")
    add("Report an issue", link: repo + "/issues")
    add("\n\nOpen source, MIT licensed. Not affiliated with any of the brands above.", secondary: true)

    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [
        .applicationName: "HaloBar",
        .applicationVersion: Updater.currentVersion,
        .version: "Requires macOS 14 or later",
        .credits: body,
    ])
}

func openBluetoothSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
        NSWorkspace.shared.open(url)
    }
}

/// Shown for buds whose control protocol HaloBar doesn't know yet (Noise).
struct LimitedSupportCard: View {
    let session: BudsSession
    @StateObject private var copied = PendingChange()

    var body: some View {
        Module(title: "Early support") {
            VStack(alignment: .leading, spacing: 8) {
                Text(session.driver.family == .pixel
                     ? "Battery works over Google's Fast Pair standard. Changing noise control needs your Google account's key for these buds, which only your phone has."
                     : session.driver.family == .jbl
                     ? (session.driver.capabilities.noiseModes.isEmpty
                        ? "Battery works through the headset's Airoha chip. Noise control and EQ use JBL's own commands, which aren't documented for this model yet."
                        : "Battery and noise control work. EQ and JBL's other settings aren't supported yet.")
                     : "Noise control, EQ and touch settings aren't available for \(session.driver.modelName) yet. Connection, switching and Auto Switch to Mac work.")
                    .font(.system(size: 12))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Copy the diagnostics and send them to the HaloBar developer to help add full support.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    session.logServices()
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(session.logLines.joined(separator: "\n"), forType: .string)
                    copied.value = true
                } label: {
                    Label(copied.value == true ? "Copied" : "Copy Diagnostics",
                          systemImage: copied.value == true ? "checkmark" : "doc.on.doc")
                }
                .controlSize(.small)
            }
        }
    }
}

/// "HaloBar x.y is available" card at the top of the panel.
struct UpdateBanner: View {
    let updater: Updater
    let release: Updater.Release
    @Environment(\.budsTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("HaloBar \(release.version) is available").font(.system(size: 12, weight: .semibold))
                Group {
                    switch updater.phase {
                    case .installing(let text): Text(text)
                    case .failed(let text): Text(text).foregroundStyle(.orange)
                    case .idle:
                        Text(updater.installedWithBrew ? "Updates with Homebrew" : "You have \(Updater.currentVersion)")
                    }
                }
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                Button("What's new") { NSWorkspace.shared.open(release.pageURL) }
                    .buttonStyle(.link).font(.system(size: 10.5))
            }
            Spacer(minLength: 4)
            if case .installing = updater.phase {
                ProgressView().controlSize(.small)
            } else {
                Button("Update") { updater.install() }
                    .buttonStyle(.borderedProminent).controlSize(.small)
            }
        }
        .padding(10)
        .background(theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Closes the panel; HaloBar keeps running in the menu bar.
struct CloseButton: View {
    @StateObject private var hover = HoverState()
    var body: some View {
        Button { StatusBarController.shared?.close() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.primary.opacity(hover.on ? 0.14 : 0.07)))
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .help("Close (Esc). HaloBar keeps running in the menu bar")
    }
}

struct TabHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Height of everything in the panel except the scrolling tab content, so the tab gets exactly the room
/// left on screen (the 3D card, noise control and footer grow as features are added).
final class PanelMetrics: ObservableObject {
    static let shared = PanelMetrics()
    var total: CGFloat = 0 { didSet { update() } }
    var tab: CGFloat = 0 { didSet { update() } }
    @Published private(set) var chrome: CGFloat = 600

    /// Room the panel may use on this screen.
    static var available: CGFloat { (NSScreen.main?.visibleFrame.height ?? 900) - 16 }
    /// Shorter screens (13–14" MacBooks) get a more compact battery card so the tabs keep room.
    static var compact: Bool { available < 900 }

    private func update() {
        guard total > 0, tab > 0 else { return }
        var c = (total - tab).rounded()
        // If the content still comes out taller than the screen allows (the measured chrome lags a frame
        // behind after a tab switch), take the overflow off the tab as well.
        let overflow = total - Self.available
        if overflow > 1 { c = max(c, chrome + overflow.rounded(.up)) }
        if abs(c - chrome) > 2 || overflow > 1 { chrome = c }
    }
}
