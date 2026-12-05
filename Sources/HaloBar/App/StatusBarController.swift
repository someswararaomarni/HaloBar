import IOBluetooth
import AppKit
import Observation
import SwiftUI

/// Borderless panel that drops down from the menu bar like Control Center's modules.
final class MenuPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 340, height: 300),
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { StatusBarController.shared?.close() }
}

/// Panel background whose hairline border follows Light/Dark mode changes while the app runs
/// (a CGColor is a snapshot, so it has to be re-resolved when the appearance changes).
final class PanelBackground: NSVisualEffectView {
    func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }
}

/// SwiftUI reports the popover's ideal height here; the panel follows it.
struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

enum PanelSizing {
    static var onHeight: ((CGFloat) -> Void)?
}

/// Hosting view that tells us whenever SwiftUI's preferred size changes, so the panel can shrink as well as grow.
final class SizingHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?
    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        DispatchQueue.main.async { [weak self] in self?.onSizeChange?() }
    }
}

/// Owns the menu bar icon and the drop-down panel.
/// Replaces SwiftUI's MenuBarExtra, whose window grows with its content but never shrinks back.
final class StatusBarController: NSObject {
    static weak var shared: StatusBarController?
    private let manager: DeviceManager
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = MenuPanel()
    private var hosting: SizingHostingView<AnyView>!
    private var clickMonitor: Any?
    private var lastHeight: CGFloat = 0

    init(manager: DeviceManager) {
        self.manager = manager
        super.init()

        hosting = SizingHostingView(rootView: AnyView(PopoverView(manager: manager)))
        hosting.sizingOptions = [.intrinsicContentSize]
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        hosting.onSizeChange = { [weak self] in self?.fitToContent() }
        PanelSizing.onHeight = { [weak self] _ in self?.fitToContent() }
        applyStyle()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(toggle)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }
        updateLabel()
        observeLabel()
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)
    }

    /// `--self-test`: opens the panel, cycles the tabs and logs sizes, so resizing can be checked without clicking.
    func runSelfTest() {
        open()
        let tabs = ["Sound", "Device", "Controls", "Sound", "Device", "Sound"]
        for (i, t) in tabs.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i + 1) * 1.2) { [self] in
                UserDefaults.standard.set(t, forKey: "tab")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
                    let f = panel.frame
                    LogFile.append("selftest tab=\(t) panel=\(Int(f.height)) content=\(Int(hosting.fittingSize.height)) hostingFrame=\(Int(hosting.frame.height)) top=\(Int(f.maxY))")
                    if i == tabs.count - 1 { close() }
                }
            }
        }
    }

    // MARK: Menu bar label

    private func updateLabel() {
        guard let button = statusItem.button else { return }
        let connected = manager.session?.status == .connected
        let state = manager.session?.driver.state
        let headphones = manager.session?.driver.isHeadphones ?? false
        let level = connected ? state?.lowestBudBattery : nil
        let style = MenuBarStyle.current
        let showPercent = UserDefaults.standard.object(forKey: "showPercent") as? Bool ?? true

        var image: NSImage?
        switch style {
        case .buds:
            image = NSImage(systemSymbolName: headphones ? "headphones" : (connected ? "earbuds" : "earbuds.case"), accessibilityDescription: "HaloBar")
        case .caseIcon:
            image = NSImage(systemSymbolName: headphones ? "headphones" : "earbuds.case.fill", accessibilityDescription: "HaloBar")
        case .ring:
            image = MenuBarStyle.ring(level: level, charging: (state?.chargingLeft ?? false) || (state?.chargingRight ?? false))
        case .percent:
            image = level == nil ? NSImage(systemSymbolName: "earbuds.case", accessibilityDescription: "HaloBar") : nil
        }
        image?.isTemplate = true
        button.image = image
        let wantsText = style == .percent || (showPercent && style != .ring)
        if wantsText, let level {
            button.title = image == nil ? "\(level)%" : " \(level)%"
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        } else {
            button.title = ""
        }
    }

    private var wasConnected = false
    private var lowPulsed = false

    /// Gentle pulse of the menu bar icon: once on connect, three times when a battery gets low.
    private func pulseIcon(times: Int) {
        guard let button = statusItem.button, times > 0 else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.28
            button.animator().alphaValue = 0.25
        }) {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.28
                button.animator().alphaValue = 1
            }) { [weak self] in self?.pulseIcon(times: times - 1) }
        }
    }

    private func animateIfNeeded() {
        let connected = manager.session?.status == .connected
        if connected, !wasConnected { pulseIcon(times: 2) }
        wasConnected = connected
        if let level = manager.session?.driver.state.lowestBudBattery, connected {
            if level <= 15, !lowPulsed { lowPulsed = true; pulseIcon(times: 3) }
            if level >= 30 { lowPulsed = false }
        }
    }

    /// Re-renders the label whenever the connection status or battery it shows changes.
    private func observeLabel() {
        withObservationTracking {
            _ = manager.session?.status
            _ = manager.session?.driver.state.lowestBudBattery
            _ = manager.session?.driver.state.chargingLeft
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                self?.updateLabel()
                self?.animateIfNeeded()
                self?.observeLabel()
            }
        }
    }

    @objc private func defaultsChanged() {
        updateLabel()
        applyStyle()
    }

    private var appliedGlass: GlassStyle?

    /// Builds the panel background for the chosen glass style and applies the Light/Dark override.
    private func applyStyle() {
        let d = UserDefaults.standard
        let appearance = AppearanceChoice(rawValue: d.string(forKey: "appearance") ?? "") ?? .system
        if panel.appearance != appearance.nsAppearance { panel.appearance = appearance.nsAppearance }

        let glass = (GlassStyle(rawValue: d.string(forKey: "glass") ?? "") ?? .frosted).effective
        guard glass != appliedGlass else { return }
        appliedGlass = glass
        hosting.removeFromSuperview()

        let container: NSView
        switch glass {
        case .liquid:
            if #available(macOS 26, *) {
                let g = NSGlassEffectView()
                g.cornerRadius = 16
                g.style = .regular
                g.contentView = hosting
                container = g
            } else {
                container = makeEffectView(material: .popover)
            }
        case .frosted:
            container = makeEffectView(material: .popover)
        case .solid:
            container = makeEffectView(material: .windowBackground)
        }
        if !(container is PanelBackground) {
            // NSGlassEffectView hosts the content itself.
        } else {
            container.addSubview(hosting)
        }
        container.frame = NSRect(origin: .zero, size: panel.frame.size)
        panel.contentView = container
        hosting.frame = container.bounds
        panel.invalidateShadow()
    }

    private func makeEffectView(material: NSVisualEffectView.Material) -> PanelBackground {
        let effect = PanelBackground()
        effect.material = material
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 0.5
        effect.updateBorder()
        return effect
    }

    // MARK: Panel

    @objc private func toggle() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            close()
            showQuickMenu()
            return
        }
        panel.isVisible ? close() : open()
    }

    // MARK: Right-click menu

    private func showQuickMenu() {
        let menu = NSMenu()
        let session = manager.session?.status == .connected ? manager.session : nil
        if let session {
            let s = session.driver.state
            var title = session.driver.modelName
            if session.driver.isHeadphones, let b = s.batteryLeft ?? s.batteryRight {
                title += "  ·  \(b)%"
            } else {
                let parts = [("L", s.batteryLeft), ("R", s.batteryRight), ("Case", s.batteryCase)].compactMap { n, v in v.map { "\(n) \($0)%" } }
                if !parts.isEmpty { title += "  ·  " + parts.joined(separator: "  ") }
            }
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").isEnabled = false
            let modes = session.driver.capabilities.noiseModes
            if !modes.isEmpty {
                menu.addItem(.separator())
                for mode in modes {
                    let item = menu.addItem(withTitle: mode.title, action: #selector(menuNoise(_:)), keyEquivalent: "")
                    item.target = self
                    item.representedObject = mode.rawValue
                    item.state = s.noiseMode == mode ? .on : .off
                    item.image = NSImage(systemSymbolName: mode.macSymbol, accessibilityDescription: nil)
                }
            }
            menu.addItem(.separator())
            let phone = menu.addItem(withTitle: "Send to Phone", action: #selector(menuPhone), keyEquivalent: "")
            phone.target = self
            phone.image = NSImage(systemSymbolName: "iphone.and.arrow.forward", accessibilityDescription: nil)
            menu.addItem(withTitle: "Disconnect", action: #selector(menuDisconnect), keyEquivalent: "").target = self
        } else if let target = manager.autoSwitchTarget {
            menu.addItem(withTitle: "Connect \(target.name)", action: #selector(menuConnect), keyEquivalent: "").target = self
        } else {
            menu.addItem(withTitle: "No buds paired", action: nil, keyEquivalent: "").isEnabled = false
        }
        // Quick connect: every paired pair of buds, one click to connect (or switch to) it.
        if manager.devices.count > (session == nil ? 1 : 0) {
            menu.addItem(.separator())
            let header = menu.addItem(withTitle: "Connect", action: nil, keyEquivalent: "")
            header.isEnabled = false
            for buds in manager.devices {
                let item = menu.addItem(withTitle: buds.name, action: #selector(menuConnectTo(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = buds.id
                item.state = buds.isConnected ? .on : .off
                item.indentationLevel = 1
                item.image = NSImage(systemSymbolName: buds.isConnected ? "earbuds" : "earbuds.case", accessibilityDescription: nil)
            }
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open HaloBar", action: #selector(menuOpen), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Pair New Buds…", action: #selector(menuPairNew), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Troubleshoot…", action: #selector(menuTroubleshoot), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit HaloBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuNoise(_ item: NSMenuItem) {
        if let raw = item.representedObject as? String, let mode = NoiseMode(rawValue: raw) { manager.session?.driver.setNoiseMode(mode) }
    }
    @objc private func menuConnect() { Commands.connect() }
    @objc private func menuDisconnect() { Commands.disconnect() }
    @objc private func menuPhone() { Commands.sendToPhone() }
    @objc private func menuOpen() { open() }
    @objc private func menuTroubleshoot() { Troubleshooter.show() }
    @objc private func menuPairNew() { PairAssistant.shared.pairNew() }
    /// Connects the chosen buds; if other buds are connected, they're disconnected first (switching).
    @objc private func menuConnectTo(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String, let buds = manager.devices.first(where: { $0.id == id }),
              !buds.isConnected else { return }
        for other in manager.devices where other.isConnected { manager.disconnect(other) }
        HUD.show(symbol: "earbuds", text: "Connecting \(buds.name)…")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.manager.connect(buds) }
    }

    func open() {
        manager.ensureSession()
        Updater.shared.checkIfStale()
        manager.refresh()
        manager.session?.driver.refresh()
        manager.panelVisible = true
        MacDevices.shared.setActive(true)
        fitToContent(force: true)
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        statusItem.button?.highlight(true)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.close()
        }
    }

    func close() {
        UserDefaults.standard.set(false, forKey: "showRadar")
        panel.orderOut(nil)
        manager.panelVisible = false
        MacDevices.shared.setActive(false)
        statusItem.button?.highlight(false)
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    /// Sizes the panel to SwiftUI's content and pins its top edge just under the menu bar icon.
    private func fitToContent(force: Bool = false) {
        let size = hosting.fittingSize
        guard size.height > 0, force || abs(size.height - lastHeight) > 0.5 else { return }
        lastHeight = size.height
        guard let button = statusItem.button, let buttonWindow = button.window else { return }
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let height = min(size.height, visible.height - 8)
        var x = anchor.midX - size.width / 2
        x = max(visible.minX + 6, min(x, visible.maxX - size.width - 6))
        let top = anchor.minY - 5
        panel.setFrame(NSRect(x: x, y: top - height, width: size.width, height: height), display: true, animate: false)
        panel.invalidateShadow()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: StatusBarController?

    /// Registered before launch finishes so a halobar:// URL that launched the app is not lost.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: s) else { return }
        Commands.handle(url)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !CommandLine.arguments.contains(where: { $0.hasPrefix("--probe") }) else { return }
        controller = StatusBarController(manager: DeviceManager.shared)
        StatusBarController.shared = controller
        Updater.shared.start()
        HotKeys.apply()
        BatteryHistory.shared.start()

        if let i = CommandLine.arguments.firstIndex(of: "--troubleshoot") {
            // Diagnostics: --troubleshoot [png] opens the troubleshooter (and saves it once the checks finish).
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                Troubleshooter.show()
                guard CommandLine.arguments.count > i + 1 else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    guard let view = NSApp.windows.first(where: { $0.title == "Troubleshoot HaloBar" })?.contentView,
                          let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
                }
            }
        }
        if CommandLine.arguments.contains("--radar-test") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { SignalTracker.shared.start() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { SignalTracker.shared.stop() }
        }
        if CommandLine.arguments.contains("--about") {
            DispatchQueue.main.async { showAbout() }
            // Diagnostics: --about <png> saves the About window.
            if let i = CommandLine.arguments.firstIndex(of: "--about"), CommandLine.arguments.count > i + 1 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    guard let view = NSApp.windows.first(where: { $0.isVisible && !($0 is MenuPanel) && !$0.className.contains("StatusBar") })?.contentView,
                          let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
                }
            }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--race-query"), CommandLine.arguments.count > i + 1 {
            // Read-only RACE queries over the live JBL session: ID:PAYLOAD,ID:PAYLOAD (hex).
            let list = CommandLine.arguments[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                guard let d = DeviceManager.shared.session?.driver as? JBLDriver else { LogFile.append("race-query: no JBL session"); return }
                for (k, item) in list.split(separator: ",").enumerated() {
                    let parts = item.split(separator: ":")
                    guard let id = UInt16(parts[0], radix: 16) else { continue }
                    let hex = parts.count > 1 ? Array(parts[1]) : []
                    let bytes = stride(from: 0, to: hex.count, by: 2).compactMap { UInt8(String(hex[$0..<$0 + 2]), radix: 16) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 0.6) { d.sendQuery(id, bytes) }
                }
            }
            return
        }
        if CommandLine.arguments.contains("--settings-test") {
            // Flips each reported setting, logs the read-back, then restores the original value.
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
                guard let d = DeviceManager.shared.session?.driver else { LogFile.append("settings-test: no session"); return }
                let s = d.state
                let originals: [(BudsToggle, Bool?, () -> Bool?)] = [
                    (.gameMode, s.gameMode, { s.gameMode }), (.sidetone, s.sidetone, { s.sidetone }),
                    (.volumeLimit, s.volumeLimit, { s.volumeLimit }), (.autoPowerOff, s.autoPowerOff, { s.autoPowerOff }),
                ]
                var t = 0.0
                for (toggle, original, read) in originals {
                    guard let original else { LogFile.append("settings-test: \(toggle) not reported"); continue }
                    for value in [!original, original] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + t) { d.setToggle(toggle, value) }
                        DispatchQueue.main.asyncAfter(deadline: .now() + t + 1.2) {
                            LogFile.append("settings-test: \(toggle) set \(value), headset reports \(read().map { "\($0)" } ?? "?")")
                        }
                        t += 1.8
                    }
                }
                if let eq = s.eqPreset {
                    for value in [0, eq] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + t) { d.setEqualizer(value) }
                        DispatchQueue.main.asyncAfter(deadline: .now() + t + 1.2) {
                            LogFile.append("settings-test: EQ slot set \(value), headset reports \(s.eqPreset.map { "\($0)" } ?? "?")")
                        }
                        t += 1.8
                    }
                }
            }
            return
        }
        if CommandLine.arguments.contains("--noise-test") {
            // Steps through the noise modes on the connected buds, logging each read-back, then restores the original.
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                guard let d = DeviceManager.shared.session?.driver else { LogFile.append("noise-test: no session"); return }
                let original = d.state.noiseMode ?? .anc
                LogFile.append("noise-test: start, current \(original)")
                for (i, m) in [NoiseMode.ambient, .off, .anc, original].enumerated() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 2.5) {
                        d.setNoiseMode(m)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            LogFile.append("noise-test: asked \(m), headset reports \(d.state.noiseMode.map { "\($0)" } ?? "unknown")")
                        }
                    }
                }
            }
            return
        }
        if CommandLine.arguments.contains("--self-test") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.controller?.runSelfTest() }
            return
        }
        guard !CommandLine.arguments.contains("--preview") else { return }
        let firstLaunch = !UserDefaults.standard.bool(forKey: "hasLaunchedBefore")
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--tour-styles"), a.count > i + 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Tour.renderStyleSheet(to: a[i + 1]) }
        } else if let i = a.firstIndex(of: "--tour") {
            // Diagnostics: --tour welcome | --tour <from-version> shows that tour regardless of what was seen.
            let arg = a.count > i + 1 ? a[i + 1] : "welcome"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if arg == "welcome" { Tour.show(pages: Tour.welcome, kind: .welcome) }
                else { Tour.show(pages: Tour.whatsNew(since: arg, upTo: Updater.currentVersion), kind: .whatsNew) }
            }
        } else {
            // New install: the welcome tour, then the panel drops down so people see where HaloBar lives.
            // After an update: what's new since the last version this Mac saw.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let shown = Tour.showIfNeeded { if firstLaunch { self.controller?.open() } }
                if firstLaunch, !shown { self.controller?.open() }
                UserDefaults.standard.set(true, forKey: "hasLaunchedBefore")
            }
        }
    }

    /// Opening HaloBar again (Finder, Launchpad, Spotlight) shows the menu bar panel instead of a window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller?.open()
        return false
    }
}

/// How HaloBar looks in the menu bar.
enum MenuBarStyle: String, CaseIterable, Identifiable {
    case buds, caseIcon, ring, percent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .buds: "Earbuds"
        case .caseIcon: "Case"
        case .ring: "Battery ring"
        case .percent: "Percentage only"
        }
    }
    static var current: MenuBarStyle {
        MenuBarStyle(rawValue: UserDefaults.standard.string(forKey: "menuBarStyle") ?? "") ?? .buds
    }

    /// A small ring filled to the battery level, with a bolt while charging.
    static func ring(level: Int?, charging: Bool) -> NSImage {
        NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let r = rect.insetBy(dx: 2, dy: 2)
            let track = NSBezierPath(ovalIn: r)
            track.lineWidth = 2
            NSColor.black.withAlphaComponent(0.3).setStroke()
            track.stroke()
            if let level {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: NSPoint(x: r.midX, y: r.midY), radius: r.width / 2,
                              startAngle: 90, endAngle: 90 - 360 * CGFloat(level) / 100, clockwise: true)
                arc.lineWidth = 2.4
                arc.lineCapStyle = .round
                NSColor.black.setStroke()
                arc.stroke()
            }
            let glyph = charging ? "bolt.fill" : "earbuds"
            if let g = NSImage(systemSymbolName: glyph, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 7, weight: .bold)) {
                let s = g.size
                g.draw(in: NSRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2, width: s.width, height: s.height))
            }
            return true
        }
    }
}
