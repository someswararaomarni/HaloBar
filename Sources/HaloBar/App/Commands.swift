import AppKit
import Foundation

/// Actions shared by the global shortcuts, the halobar:// URL scheme (Shortcuts, Focus automations,
/// Terminal) and the widgets.
///
///   halobar://open                      show the panel
///   halobar://noise/cycle | off | anc | ambient | adaptive
///   halobar://connect · disconnect · toggle-connection · send-to-phone
///   halobar://game/on | off · halobar://find/on | off
enum Commands {
    static var manager: DeviceManager { .shared }
    private static var driver: BudsDriver? {
        manager.session?.status == .connected ? manager.session?.driver : nil
    }

    static func handle(_ url: URL, attempt: Int = 0) {
        guard url.scheme == "halobar" else { return }
        let parts = ([url.host ?? ""] + url.pathComponents.filter { $0 != "/" }).map { $0.lowercased() }
        // Right after launch (a URL can start HaloBar) the buds may not be connected yet: try again shortly.
        if driver == nil, ["noise", "game", "find"].contains(parts.first ?? ""), attempt < 6 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { handle(url, attempt: attempt + 1) }
            return
        }
        LogFile.append("URL command: \(url.absoluteString)")
        switch (parts.first ?? "", parts.count > 1 ? parts[1] : "") {
        case ("open", _), ("", _): StatusBarController.shared?.open()
        case ("noise", "cycle"): cycleNoise()
        case ("noise", let m): if let mode = NoiseMode(rawValue: m) { setNoise(mode) }
        case ("connect", _): connect()
        case ("disconnect", _): disconnect()
        case ("toggle-connection", _): toggleConnection()
        case ("phone", _), ("send-to-phone", _): sendToPhone()
        case ("game", let v): driver?.setToggle(.gameMode, v != "off")
        case ("find", let v): driver?.setFindBuds(v != "off")
        default: LogFile.append("Unknown command \(url.absoluteString)")
        }
    }

    static func setNoise(_ mode: NoiseMode) {
        guard let d = driver, d.capabilities.noiseModes.contains(mode) else { return }
        d.setNoiseMode(mode)
        HUD.show(symbol: mode.macSymbol, text: mode.shortTitle)
    }

    /// Off → Noise Cancelling → Transparency → Adaptive → Off, skipping modes the buds lack.
    static func cycleNoise() {
        guard let d = driver else { HUD.show(symbol: "earbuds", text: "Not connected"); return }
        let modes = d.capabilities.noiseModes
        guard !modes.isEmpty else { return }
        let i = d.state.noiseMode.flatMap { modes.firstIndex(of: $0) } ?? -1
        setNoise(modes[(i + 1) % modes.count])
    }

    static func connect() {
        guard let buds = manager.autoSwitchTarget, !buds.isConnected else { return }
        HUD.show(symbol: "earbuds", text: "Connecting…")
        manager.connect(buds)
    }

    static func disconnect() {
        guard let buds = manager.devices.first(where: \.isConnected) else { return }
        HUD.show(symbol: "earbuds.case", text: "Disconnected")
        manager.disconnect(buds)
    }

    /// Hands the buds back to the phone right away (for buds without Auto Switch, like Galaxy Buds with a Mac).
    /// The Mac can only let go: the phone has to connect by itself or be told to, so the message says so.
    /// Auto Switch leaves the buds alone until they're connected to this Mac again (see `PhoneHold`).
    static func sendToPhone() {
        guard let buds = manager.devices.first(where: \.isConnected) else { return }
        HUD.show(symbol: "iphone.and.arrow.forward", text: "Disconnected", detail: "Tap \(buds.name) on your phone to connect.")
        LogFile.append("Send to phone: \(buds.name)")
        manager.sendToPhone(buds)
    }

    static func toggleConnection() {
        manager.devices.contains(where: \.isConnected) ? disconnect() : connect()
    }
}

/// Small on-screen confirmation like the macOS volume HUD, shown for shortcut actions.
enum HUD {
    private static var window: NSPanel?
    private static var hideWork: DispatchWorkItem?

    /// Diagnostics: the pop-up's view, to save as an image.
    static var view: NSView? { window?.contentView }

    /// `detail` is an instruction under the title; the pop-up is then wider and stays longer.
    static func show(symbol: String, text: String, detail: String? = nil) {
        let width: CGFloat = detail == nil ? 200 : 300, lift: CGFloat = detail == nil ? 0 : 34
        let panel = window ?? {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 160), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window = p
            return p
        }()
        panel.setContentSize(NSSize(width: width, height: 160 + lift))
        let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: 160 + lift))
        effect.material = .hudWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 18
        let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        image.symbolConfiguration = .init(pointSize: 54, weight: .regular)
        image.contentTintColor = .labelColor
        image.frame = NSRect(x: 0, y: 50 + lift, width: width, height: 80)
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.alignment = .center
        label.frame = NSRect(x: 0, y: 18 + lift, width: width, height: 22)
        effect.addSubview(image)
        effect.addSubview(label)
        if let detail {
            let note = NSTextField(wrappingLabelWithString: detail)
            note.font = .systemFont(ofSize: 12)
            note.textColor = .secondaryLabelColor
            note.alignment = .center
            note.isSelectable = false
            note.frame = NSRect(x: 16, y: 14, width: width - 32, height: 34)
            effect.addSubview(note)
        }
        panel.contentView = effect
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - width / 2, y: screen.minY + screen.height * 0.18))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; panel.animator().alphaValue = 0 }) { panel.orderOut(nil) }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (detail == nil ? 1.2 : 4), execute: work)
    }
}
