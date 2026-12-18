import AppKit
import SwiftUI

/// The welcome tour for a new install, and a short "What's New" tour after an update.
/// Only the features added since the version the user last saw are shown.
enum Tour {
    struct Page: Identifiable {
        let id = UUID()
        let symbol: String
        let colors: [Color]
        let title: String
        let text: String
        var chips: [String] = []
        var demo: Demo = .none
    }

    enum Demo { case none, welcome, keys, rings, menu, history, radar }

    // MARK: Pages

    static let welcome: [Page] = [
        Page(symbol: "earbuds", colors: [.purple, .blue], title: "Welcome to HaloBar",
             text: "Your earbuds' phone-app controls, now in the Mac menu bar.", demo: .welcome),
        Page(symbol: "menubar.arrow.up.rectangle", colors: [.blue, .teal], title: "It lives in your menu bar",
             text: "Click the earbuds icon at the top of the screen for battery, noise control, EQ and more. Right-click it for a quick menu.",
             chips: ["Battery", "Noise control", "EQ", "Touch controls", "Find my buds"], demo: .menu),
        Page(symbol: "keyboard", colors: [.indigo, .purple], title: "Shortcuts from anywhere",
             text: "Press ⌃⌥⌘N in any app to cycle noise control. Shortcuts and Focus can switch modes too, with halobar:// links.",
             demo: .keys),
        Page(symbol: "rectangle.3.group", colors: [.teal, .green], title: "Widgets",
             text: "Add HaloBar to your desktop: right-click the desktop → Edit Widgets. The medium size has noise buttons.",
             demo: .rings),
        Page(symbol: "laptopcomputer.and.arrow.down", colors: [.orange, .pink], title: "Auto Switch to Mac",
             text: "Start playing something on your Mac and HaloBar brings your buds over. After a quiet period it hands them back to your phone.",
             chips: ["Device tab → Connection"]),
        Page(symbol: "battery.75percent", colors: [.green, .mint], title: "Battery history & health",
             text: "See how each bud drains over 24 hours or 7 days, how long a charge lasts, and whether one battery is wearing out.",
             demo: .history),
        Page(symbol: "checkmark.seal.fill", colors: [.purple, .pink], title: "You're all set",
             text: "Connect your buds in System Settings → Bluetooth if you haven't yet. HaloBar finds them on its own."),
    ]

    /// New features per release. A user updating from an older version sees every release after it.
    static let releases: [(version: String, pages: [Page])] = [
        ("1.6.0", [
            Page(symbol: "arrow.down.circle.fill", colors: [.blue, .cyan], title: "One-click updates",
                 text: "When a new HaloBar is out, a card appears in the panel. Click Update and HaloBar updates itself, with or without Homebrew."),
        ]),
        ("1.6.1", [
            Page(symbol: "rectangle.3.group", colors: [.teal, .green], title: "Widgets",
                 text: "Battery rings for your buds and case on the desktop, with noise buttons on the medium size.", demo: .rings),
            Page(symbol: "keyboard", colors: [.indigo, .purple], title: "Keyboard shortcuts",
                 text: "⌃⌥⌘N cycles noise control from any app. Shortcuts and Focus can use halobar:// links.", demo: .keys),
            Page(symbol: "battery.75percent", colors: [.green, .mint], title: "Battery history & health",
                 text: "Charts for each bud and an estimate of playtime per charge, in the Device tab.", demo: .history),
        ]),
        ("1.7.0", [
            Page(symbol: "battery.100percent", colors: [.blue, .teal], title: "All your devices' batteries",
                 text: "The Device tab now lists every Bluetooth device connected to this Mac with its battery: AirPods, Magic Keyboard, Mouse, Trackpad and more."),
            Page(symbol: "cursorarrow.click.2", colors: [.blue, .indigo], title: "Right-click menu",
                 text: "Right-click the menu bar icon to switch noise mode, connect or disconnect without opening the panel. Close the panel with ✕ or Esc.", demo: .menu),
            Page(symbol: "paintpalette.fill", colors: [.pink, .orange], title: "Make it yours",
                 text: "Pick your own accent colour and a menu bar icon style in Device → Appearance. Your buds now fly out of the case when they connect.",
                 chips: ["Accent colour", "Battery ring icon", "Connect animation"]),
            Page(symbol: "bell.badge.fill", colors: [.orange, .red], title: "Smarter battery alerts",
                 text: "A heads-up when your buds are fully charged, and an evening reminder when the case is low."),
            Page(symbol: "checkmark.bubble.fill", colors: [.green, .teal], title: "Tell us your model works",
                 text: "Device → About → Report how this model works fills in a GitHub issue for you, so more buds get verified."),
        ]),
        ("1.7.1", [
            Page(symbol: "dot.radiowaves.left.and.right", colors: [.blue, .indigo], title: "Find by signal",
                 text: "Lost a bud nearby? Controls → Find My Earbuds shows a live radar: walk around with your MacBook and follow Warmer and Colder.",
                 demo: .radar),
            Page(symbol: "hourglass", colors: [.green, .mint], title: "Battery forecast",
                 text: "See when your buds will run out, like \u{201C}Lasts until about 8:00 pm\u{201D}, in the panel and the widget. In the evening you also get a short summary of your listening day."),
            Page(symbol: "earbuds", colors: [.purple, .pink], title: "Buds that react",
                 text: "The 3D buds tip over when you take one out, slip into the case when you put it back, and glow while charging. New colours and Matte, Chrome and Frosted surfaces too.",
                 chips: ["Midnight", "Rose Gold", "Sunset", "Aurora"]),
            Page(symbol: "iphone.and.arrow.forward", colors: [.orange, .pink], title: "Send to Phone & quick connect",
                 text: "Hand your buds back to your phone in one click (⌃⌥⌘P), great for Galaxy Buds. Right-click the menu bar icon to switch between all your paired buds."),
            Page(symbol: "stethoscope", colors: [.teal, .blue], title: "Troubleshooter",
                 text: "Buds not working? Device → HaloBar → Troubleshoot checks each step from Bluetooth to the control channel and fixes the first problem it finds."),
        ]),
        ("1.7.2", [
            Page(symbol: "rectangle.topthird.inset.filled", colors: [.purple, .blue], title: "Connect pop-up",
                 text: "When your buds connect, a pop-up drops from the top of the screen with your spinning 3D buds and their battery. Click it to open HaloBar."),
            Page(symbol: "figure.walk", colors: [.teal, .green], title: "A scene for every moment",
                 text: "The battery card now shows what your buds are doing: working at a desk or walking outside, with noise control blocking or letting in the world, and charging scenes when they're in the case."),
            Page(symbol: "bolt.fill", colors: [.indigo, .purple], title: "Thunder Myth",
                 text: "Prefer a battle? Device → Appearance → Scene style → Thunder Myth: a toy thunder god shields you from a roaring frost giant."),
        ]),
        ("1.8.0", [
            Page(symbol: "earbuds", colors: [.blue, .teal], title: "Pairing pop-up",
                 text: "Put supported buds in pairing mode nearby and a pop-up offers to pair them. Press Pair, click Connect in Bluetooth settings, and it takes care of the rest."),
            Page(symbol: "music.quarternote.3", colors: [.orange, .pink], title: "Sound themes",
                 text: "Chimes for connect, disconnect, fully charged and low battery. Pick Soft, Hero, Thunder, Cosmic or Arcade in Device → HaloBar → Sounds."),
            Page(symbol: "snowflake", colors: [.cyan, .indigo], title: "Seasonal touches",
                 text: "The battery card dresses up for the season: kites at Sankranti, colour at Holi, rain in the monsoon, diyas at Diwali, snow in winter. Change it in Appearance."),
            Page(symbol: "mic.fill", colors: [.green, .teal], title: "Microphone choice",
                 text: "HaloBar keeps the Mac's mic by default, so your music stays in full quality. Switch to the earbuds' mic in Sound → Microphone."),
            Page(symbol: "ear.trianglebadge.exclamationmark", colors: [.orange, .red], title: "Loud volume warning",
                 text: "Turn the buds up past 60% and a pop-up reminds you to protect your hearing, with a one-click Lower button. Set the limit in Device → HaloBar."),
        ]),
        ("1.8.1", [
            Page(symbol: "earbuds", colors: [.purple, .blue], title: "Galaxy Buds, whatever their name",
                 text: "Buds named like \"Alex's Buds4 Pro\" are now recognised, and HaloBar connects even when macOS wrongly reports them as disconnected."),
            Page(symbol: "iphone.and.arrow.forward", colors: [.orange, .pink], title: "Send to Phone stays sent",
                 text: "Send to Phone, then tap the buds on your phone. Auto Switch leaves them there until you connect them to this Mac again."),
        ]),
    ]

    static func whatsNew(since old: String, upTo current: String) -> [Page] {
        releases.filter { Updater.isNewer($0.version, than: old) && !Updater.isNewer($0.version, than: current) }
            .flatMap(\.pages)
    }

    // MARK: When to show

    /// New install: the full tour. Update: what's new since the last version seen. Otherwise nothing.
    static func showIfNeeded(onFinish: @escaping () -> Void) -> Bool {
        let d = UserDefaults.standard
        let current = Updater.currentVersion
        let seen = d.string(forKey: "tourSeenVersion")
        defer { d.set(current, forKey: "tourSeenVersion") }
        if seen == nil, !d.bool(forKey: "hasLaunchedBefore") {
            show(pages: welcome, kind: .welcome, onFinish: onFinish)
            return true
        }
        // People updating from a version before the tour existed get this release's highlights.
        let from = seen ?? releases.last(where: { Updater.isNewer(current, than: $0.version) })?.version ?? current
        let pages = whatsNew(since: from, upTo: current)
        guard Updater.isNewer(current, than: from), !pages.isEmpty else { return false }
        show(pages: pages, kind: .whatsNew, onFinish: onFinish)
        return true
    }

    enum Kind { case welcome, whatsNew }

    private static var window: NSWindow?

    static func show(pages: [Page], kind: Kind, onFinish: @escaping () -> Void = {}) {
        window?.close()
        let brand = DeviceManager.shared.session.flatMap { s in
            ThemeBrand.of(family: s.driver.family, name: s.driver.modelName) }.map { b -> Color in
            let v = b.colors.light
            return Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
        }
        let palette = TourPalette.current
        let themed = pages.map { p -> Page in
            var q = p
            q = Page(symbol: p.symbol, colors: palette.colors(p.colors, brand: brand), title: p.title, text: p.text, chips: p.chips, demo: p.demo)
            return q
        }
        let model = TourModel(pages: themed, kind: kind)
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 470),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.title = kind == .welcome ? "Welcome to HaloBar" : "What's New in HaloBar"
        let effect = NSVisualEffectView()
        effect.material = .underWindowBackground
        effect.blendingMode = .behindWindow
        effect.state = .active
        let host = NSHostingView(rootView: TourView(model: model) {
            window?.close()
            window = nil
            onFinish()
        })
        host.frame = effect.bounds
        host.autoresizingMask = [.width, .height]
        effect.addSubview(host)
        w.contentView = effect
        w.center()
        window = w
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
        snapshotIfRequested(host, model)
    }

    /// `--tour-styles <png>` renders every hero style × palette for three sample pages into one sheet.
    static func renderStyleSheet(to path: String) {
        let samples = [welcome[2], releases.last!.pages[1], releases.last!.pages[2]]
        let sheet = VStack(alignment: .leading, spacing: 18) {
            ForEach(TourPalette.allCases, id: \.self) { pal in
                Text(pal.title).font(.system(size: 20, weight: .bold))
                HStack(spacing: 14) {
                    ForEach(TourHeroStyle.allCases, id: \.self) { st in
                        VStack(spacing: 8) {
                            VStack(spacing: 10) {
                                ForEach(samples) { sp in
                                    let p = Page(symbol: sp.symbol, colors: pal.colors(sp.colors, brand: Color(red: 0.05, green: 0.61, blue: 0.61)),
                                                 title: sp.title, text: sp.text)
                                    Hero(page: p, shown: true, style: st).frame(width: 220, height: 210)
                                }
                            }
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.97)))
                            Text(st.title).font(.system(size: 13, weight: .semibold))
                        }
                    }
                }
            }
        }
        .padding(24)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: sheet)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let w = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = host
        w.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            NSApp.terminate(nil)
        }
    }

    /// `--tour-snapshot <dir>` saves every page as PNG (used to check the layout without clicking).
    private static func snapshotIfRequested(_ host: NSView, _ model: TourModel) {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--tour-snapshot"), a.count > i + 1 else { return }
        let dir = a[i + 1]
        for p in 0..<model.pages.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(p) * 1.6 + 1.4) {
                model.go(to: p)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/tour-\(p).png"))
                    if p == model.pages.count - 1 { NSApp.terminate(nil) }
                }
            }
        }
    }
}

final class TourModel: ObservableObject {
    let pages: [Tour.Page]
    let kind: Tour.Kind
    @Published var index = 0
    @Published var forward = true
    @Published var tick = 0   // restarts the page's demo animation

    init(pages: [Tour.Page], kind: Tour.Kind) {
        self.pages = pages
        self.kind = kind
    }

    var isLast: Bool { index == pages.count - 1 }

    func go(to i: Int) {
        guard pages.indices.contains(i), i != index else { return }
        forward = i > index
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { index = i }
        tick += 1
    }
}

// MARK: - Styles (Halo ring in HaloBar violet is the default; the others stay for --tour-styles comparisons)

/// How the big picture at the top of each tour page is drawn.
enum TourHeroStyle: String, CaseIterable {
    case softHalo      // pastel disc, gradient symbol (current)
    case appTile       // rounded-square gradient tile, white symbol, like an app icon
    case glassOrb      // glossy sphere with glow and a white symbol
    case ringOutline   // thin gradient ring, symbol inside, airy
    case minimal       // symbol only, hierarchical colour, no backdrop
    case spotlight     // dark rounded card with a coloured glow behind the symbol

    var title: String {
        switch self {
        case .softHalo: "A · Soft halo"
        case .appTile: "B · App tile"
        case .glassOrb: "C · Glass orb"
        case .ringOutline: "D · Halo ring"
        case .minimal: "E · Minimal"
        case .spotlight: "F · Spotlight"
        }
    }
    static var current: TourHeroStyle {
        TourHeroStyle(rawValue: UserDefaults.standard.string(forKey: "tourHeroStyle") ?? "") ?? .ringOutline
    }
}

/// Which colours the pages use.
enum TourPalette: String, CaseIterable {
    case perPage       // each page its own pair (current)
    case haloViolet    // one HaloBar violet → blue family for every page
    case brand         // the connected buds' brand colour on every page
    var title: String {
        switch self {
        case .perPage: "1 · Colour per page"
        case .haloViolet: "2 · HaloBar violet"
        case .brand: "3 · Your buds' brand"
        }
    }
    static var current: TourPalette {
        TourPalette(rawValue: UserDefaults.standard.string(forKey: "tourPalette") ?? "") ?? .haloViolet
    }
    func colors(_ page: [Color], brand: Color?) -> [Color] {
        switch self {
        case .perPage: page
        case .haloViolet: [Color(red: 0.48, green: 0.25, blue: 0.95), Color(red: 0.25, green: 0.45, blue: 1.0)]
        case .brand: brand.map { [$0, $0.opacity(0.75)] } ?? page
        }
    }
}

// MARK: - Views

struct TourView: View {
    @ObservedObject var model: TourModel
    let finish: () -> Void
    @StateObject private var launchAtLogin = LaunchAtLoginModel()

    var body: some View {
        let page = model.pages[model.index]
        VStack(spacing: 0) {
            HStack {
                if model.kind == .whatsNew {
                    Text("What's New in \(Updater.currentVersion)")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.quaternary, in: Capsule())
                }
                Spacer()
                if !model.isLast {
                    Button("Skip") { finish() }.buttonStyle(.plain).foregroundStyle(.secondary).font(.system(size: 12))
                }
            }
            .padding(.horizontal, 22).padding(.top, 14).frame(height: 40)

            ZStack {
                PageView(page: page, tick: model.tick)
                    .id(model.index)
                    .transition(.asymmetric(
                        insertion: .move(edge: model.forward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: model.forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            if model.kind == .welcome, model.isLast {
                Toggle("Open HaloBar at login", isOn: Binding(get: { launchAtLogin.isOn }, set: { launchAtLogin.set($0) }))
                    .toggleStyle(.switch).controlSize(.small).font(.system(size: 12))
                    .padding(.bottom, 10)
            }

            HStack {
                Button { model.go(to: model.index - 1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).font(.system(size: 14, weight: .semibold))
                    .opacity(model.index == 0 ? 0 : 1)
                    .frame(width: 80, alignment: .leading)
                Spacer()
                HStack(spacing: 7) {
                    ForEach(model.pages.indices, id: \.self) { i in
                        Capsule()
                            .fill(i == model.index ? AnyShapeStyle(LinearGradient(colors: page.colors, startPoint: .leading, endPoint: .trailing))
                                                   : AnyShapeStyle(Color.secondary.opacity(0.3)))
                            .frame(width: i == model.index ? 22 : 7, height: 7)
                            .onTapGesture { model.go(to: i) }
                    }
                }
                Spacer()
                Button(model.isLast ? (model.kind == .welcome ? "Get Started" : "Done") : "Next") {
                    model.isLast ? finish() : model.go(to: model.index + 1)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(page.colors.first)
                .frame(width: 110, alignment: .trailing)
            }
            .padding(.horizontal, 24).padding(.bottom, 22)
        }
        .frame(width: 560, height: 470)
    }
}

struct PageView: View {
    let page: Tour.Page
    let tick: Int
    @StateObject private var appear = Appear()

    var body: some View {
        VStack(spacing: 16) {
            Hero(page: page, shown: appear.on)
                .frame(height: 170)
            Text(page.title)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .offset(y: appear.on ? 0 : 14).opacity(appear.on ? 1 : 0)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.12), value: appear.on)
            Text(page.text)
                .font(.system(size: 13.5)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 420)
                .offset(y: appear.on ? 0 : 14).opacity(appear.on ? 1 : 0)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.2), value: appear.on)
            if !page.chips.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(page.chips.enumerated()), id: \.offset) { i, chip in
                        Text(chip).font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(page.colors.first!.opacity(0.15), in: Capsule())
                            .foregroundStyle(page.colors.first!)
                            .scaleEffect(appear.on ? 1 : 0.6).opacity(appear.on ? 1 : 0)
                            .animation(.spring(response: 0.45, dampingFraction: 0.65).delay(0.3 + Double(i) * 0.06), value: appear.on)
                    }
                }
            }
        }
        .padding(.horizontal, 30)
        .onAppear { DispatchQueue.main.async { appear.on = true } }
    }
}

final class Appear: ObservableObject { @Published var on = false }

/// The big animated picture at the top of each page.
struct Hero: View {
    let page: Tour.Page
    let shown: Bool
    var style: TourHeroStyle = .current

    var body: some View {
        let c = page.colors
        ZStack {
            Group {
                switch style {
                case .softHalo:
                    Circle().fill(LinearGradient(colors: c.map { $0.opacity(0.22) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 170, height: 170)
                case .appTile:
                    RoundedRectangle(cornerRadius: 38, style: .continuous)
                        .fill(LinearGradient(colors: c, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 150, height: 150)
                        .shadow(color: c[0].opacity(0.45), radius: 18, y: 10)
                case .glassOrb:
                    ZStack {
                        Circle().fill(c[0].opacity(0.35)).frame(width: 190, height: 190).blur(radius: 30)
                        Circle().fill(RadialGradient(colors: [c.last!.opacity(0.95), c[0]], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 5, endRadius: 110))
                            .frame(width: 150, height: 150)
                        Ellipse().fill(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom))
                            .frame(width: 100, height: 52).offset(y: -42)
                    }
                case .ringOutline:
                    ZStack {
                        // The welcome page draws this ring itself, tracing it in.
                        if page.demo != .welcome {
                            Circle().stroke(LinearGradient(colors: c, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
                                .frame(width: 160, height: 160)
                        }
                        Circle().stroke(c[0].opacity(0.18), lineWidth: 14).frame(width: 186, height: 186)
                    }
                case .minimal:
                    EmptyView()
                case .spotlight:
                    ZStack {
                        RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color(white: 0.1))
                            .frame(width: 210, height: 160)
                        Circle().fill(c[0].opacity(0.75)).frame(width: 110, height: 110).blur(radius: 38)
                    }
                }
            }
            .scaleEffect(shown ? 1 : 0.4)
            .animation(.spring(response: 0.6, dampingFraction: 0.6), value: shown)
            switch page.demo {
            case .keys: KeysDemo(colors: page.colors, shown: shown).scaleEffect(style == .ringOutline ? 0.62 : 1)
            case .rings: RingsDemo(colors: page.colors, shown: shown).scaleEffect(style == .ringOutline ? 0.66 : 1)
            case .history: HistoryDemo(colors: page.colors, shown: shown)
            case .menu: MenuDemo(colors: page.colors, shown: shown).scaleEffect(style == .ringOutline ? 0.72 : 1).offset(x: style == .ringOutline ? -14 : 0)
            case .welcome: WelcomeDemo(colors: page.colors, shown: shown)
            case .radar: RadarDemo(colors: page.colors, shown: shown)
            case .none: Symbol(page: page, shown: shown, style: style)
            }
        }
    }
}

struct Symbol: View {
    let page: Tour.Page
    let shown: Bool
    var style: TourHeroStyle = .current
    var body: some View {
        let onColour = [.appTile, .glassOrb, .spotlight].contains(style)
        Image(systemName: page.symbol)
            .font(.system(size: style == .minimal ? 84 : 64, weight: .semibold))
            .symbolRenderingMode(style == .minimal ? .hierarchical : .monochrome)
            .foregroundStyle(onColour ? AnyShapeStyle(Color.white)
                             : AnyShapeStyle(LinearGradient(colors: page.colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
            .shadow(color: onColour ? .black.opacity(0.2) : .clear, radius: 4, y: 2)
            .symbolEffect(.bounce, value: shown)
            .scaleEffect(shown ? 1 : 0.3).rotationEffect(.degrees(shown ? 0 : -25))
            .animation(.spring(response: 0.55, dampingFraction: 0.55).delay(0.05), value: shown)
    }
}

struct WelcomeDemo: View {
    let colors: [Color]
    let shown: Bool
    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: shown ? 1 : 0)
                .stroke(AngularGradient(colors: colors + [colors[0]], center: .center), style: StrokeStyle(lineWidth: TourHeroStyle.current == .ringOutline ? 3 : 5, lineCap: .round))
                .frame(width: TourHeroStyle.current == .ringOutline ? 160 : 150, height: TourHeroStyle.current == .ringOutline ? 160 : 150)
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 1.1), value: shown)
            Image(systemName: "earbuds")
                .font(.system(size: 62, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .offset(y: shown ? 0 : 50).opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.7, dampingFraction: 0.6).delay(0.25), value: shown)
        }
    }
}

struct KeysDemo: View {
    let colors: [Color]
    let shown: Bool
    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(["⌃", "⌥", "⌘", "N"].enumerated()), id: \.offset) { i, k in
                Text(k)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.background).shadow(color: .black.opacity(0.18), radius: shown ? 1 : 5, y: shown ? 1 : 4))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(i == 3 ? colors[0] : .clear, lineWidth: 2))
                    .offset(y: shown ? 3 : -30).opacity(shown ? 1 : 0)
                    .animation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.1 + Double(i) * 0.12), value: shown)
            }
        }
    }
}

struct RingsDemo: View {
    let colors: [Color]
    let shown: Bool
    var body: some View {
        HStack(spacing: 14) {
            ForEach(Array([("L", 0.82), ("R", 0.76), ("Case", 0.54)].enumerated()), id: \.offset) { i, item in
                VStack(spacing: 5) {
                    ZStack {
                        Circle().stroke(.quaternary, lineWidth: 6)
                        Circle().trim(from: 0, to: shown ? item.1 : 0)
                            .stroke(colors[0], style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 1).delay(0.2 + Double(i) * 0.15), value: shown)
                        Text("\(Int(item.1 * 100))").font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .frame(width: 46, height: 46)
                    Text(item.0).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(.background.opacity(0.8)).shadow(color: .black.opacity(0.12), radius: 8, y: 3))
        .scaleEffect(shown ? 1 : 0.7)
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: shown)
    }
}

/// A battery that drains a little while a health pulse beats beside it.
struct HistoryDemo: View {
    let colors: [Color]
    let shown: Bool
    var body: some View {
        let grad = LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
        HStack(spacing: 2) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(grad, lineWidth: 3)
                    .frame(width: 78, height: 40)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(grad)
                    .frame(width: shown ? 44 : 70, height: 30)
                    .padding(.leading, 5)
                    .animation(.easeInOut(duration: 1.4).delay(0.3), value: shown)
            }
            RoundedRectangle(cornerRadius: 2).fill(colors[0]).frame(width: 5, height: 14)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "heart.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.pink)
                .padding(4)
                .background(Circle().fill(.background))
                .offset(x: 14, y: -18)
                .scaleEffect(shown ? 1 : 0.2).opacity(shown ? 1 : 0)
                .symbolEffect(.pulse, options: .repeating, isActive: shown)
                .animation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.6), value: shown)
        }
    }
}

/// Sonar rings pulse out while the buds' dot glides in towards the centre.
struct RadarDemo: View {
    let colors: [Color]
    let shown: Bool
    var body: some View {
        ZStack {
            ForEach(0..<3) { i in
                Circle().stroke(colors[0].opacity(0.2), lineWidth: 1).frame(width: CGFloat(40 + i * 34), height: CGFloat(40 + i * 34))
            }
            ForEach(0..<2) { i in
                Circle().stroke(colors[0].opacity(shown ? 0 : 0.6), lineWidth: 2)
                    .frame(width: shown ? 130 : 10, height: shown ? 130 : 10)
                    .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(Double(i) * 0.9), value: shown)
            }
            Image(systemName: "laptopcomputer").font(.system(size: 13)).foregroundStyle(.secondary)
            Image(systemName: "earbuds")
                .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
                .offset(x: shown ? 22 : 52, y: shown ? -26 : -50)
                .animation(.spring(response: 1.4, dampingFraction: 0.8).delay(0.3), value: shown)
        }
    }
}

struct MenuDemo: View {
    let colors: [Color]
    let shown: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "earbuds").font(.system(size: 11))
                Text("90%").font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 5).fill(colors[0].opacity(0.25)))
            .padding(.leading, 70)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(["Off", "Noise Cancelling", "Transparency", "Disconnect"].enumerated()), id: \.offset) { i, item in
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).opacity(i == 1 ? 1 : 0)
                        Text(item).font(.system(size: 11))
                    }
                    .opacity(shown ? 1 : 0).offset(y: shown ? 0 : -6)
                    .animation(.easeOut(duration: 0.3).delay(0.35 + Double(i) * 0.07), value: shown)
                }
            }
            .padding(10)
            .frame(width: 150, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(.background).shadow(color: .black.opacity(0.18), radius: 8, y: 3))
            .padding(.leading, 40).padding(.top, 4)
            .scaleEffect(shown ? 1 : 0.85, anchor: .top).opacity(shown ? 1 : 0)
            .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(0.2), value: shown)
        }
    }
}
