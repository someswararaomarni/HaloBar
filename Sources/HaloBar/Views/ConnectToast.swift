import AppKit
import SceneKit
import SwiftUI

/// A black pill that drops from the top of the screen when buds connect, like the iPhone's AirPods
/// pop-up: a small spinning 3D model, the name, and battery rings that fill in. Click it to open the panel.
enum ConnectToast {
    private static var panel: NSPanel?
    private static var hideWork: DispatchWorkItem?
    private static let model = ToastModel()
    static let size = NSSize(width: 460, height: 96)

    static var enabled: Bool { UserDefaults.standard.object(forKey: "connectToast") as? Bool ?? true }

    static func show(_ session: BudsSession, force: Bool = false) {
        guard force || (enabled && !DeviceManager.shared.panelVisible) else { return }
        let p = panel ?? makePanel()
        panel = p
        model.session = session
        model.expanded = false
        model.showModel = false
        model.hovering = false
        if let screen = NSScreen.main {
            let f = screen.frame, v = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: v.maxY - size.height - 8))
        }
        p.alphaValue = 1
        p.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.72)) { model.expanded = true }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            if model.expanded { withAnimation(.easeOut(duration: 0.25)) { model.showModel = true } }
        }
        scheduleHide(after: 4.5)
    }

    static func scheduleHide(after seconds: Double) {
        hideWork?.cancel()
        let work = DispatchWorkItem { hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    static func hide() {
        guard model.expanded else { return }
        if model.hovering { scheduleHide(after: 1.5); return }
        model.showModel = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { model.expanded = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard !model.expanded else { return }
            panel?.orderOut(nil)
        }
    }

    /// Diagnostics: shows the toast and saves its window as frames while it opens, holds and closes.
    static func captureFrames(_ session: BudsSession, to dir: String) {
        let s = session.driver.state
        s.batteryLeft = s.batteryLeft ?? 86; s.batteryRight = s.batteryRight ?? 81
        show(session, force: true)
        guard let view = panel?.contentView else { return }
        for k in 0..<56 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 0.1) {
                PreviewWindow.snapshot(view, to: String(format: "%@/toast-%03d.png", dir, k))
                if k == 55 { NSApp.terminate(nil) }
            }
        }
    }

    private static func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.isMovable = false
        let host = NSHostingView(rootView: ToastView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
        p.contentView = host
        return p
    }
}

final class ToastModel: ObservableObject {
    @Published var session: BudsSession?
    @Published var expanded = false
    @Published var hovering = false
    /// The 3D model is added once the pill has finished growing, and removed before it shrinks.
    @Published var showModel = false
}

struct ToastView: View {
    @ObservedObject var model: ToastModel

    var body: some View {
        let e = model.expanded
        ZStack(alignment: .top) {
            if let session = model.session {
                ToastContent(session: session, expanded: e, showModel: model.showModel)
                    .frame(width: e ? 450 : 130, height: e ? 84 : 34)
                    .background(
                        RoundedRectangle(cornerRadius: e ? 30 : 17, style: .continuous)
                            .fill(Color.black)
                            .shadow(color: .black.opacity(e ? 0.35 : 0), radius: 18, y: 8)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: e ? 30 : 17, style: .continuous))
                    .scaleEffect(model.hovering ? 1.02 : 1)
                    .opacity(e ? 1 : 0)
                    .offset(y: e ? 0 : -20)
                    .onHover { h in withAnimation(.snappy) { model.hovering = h } }
                    .onTapGesture {
                        ConnectToast.hide()
                        StatusBarController.shared?.open()
                    }
            }
        }
        .frame(width: ConnectToast.size.width, height: ConnectToast.size.height, alignment: .top)
        .environment(\.colorScheme, .dark)
    }
}

struct ToastContent: View {
    let session: BudsSession
    let expanded: Bool
    let showModel: Bool

    var body: some View {
        let driver = session.driver
        let state = driver.state
        let tint = BudsTheme.make(brand: ThemeBrand.of(family: driver.family, name: driver.modelName),
                                  palette: .brand, glass: .solid,
                                  custom: AccentColors.custom(for: session.address)).accent
        HStack(spacing: 12) {
            // Only while expanded: the 3D view is an AppKit view and wouldn't be clipped by the collapsed pill.
            ZStack {
                if showModel {
                    ToastBuds(driver: driver, address: session.address).transition(.opacity)
                }
            }
            .frame(width: driver.isHeadphones ? 64 : 118, height: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(driver.modelName).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text("Connected").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            .opacity(expanded ? 1 : 0)
            .offset(x: expanded ? 0 : -10)
            .animation(.easeOut(duration: 0.3).delay(expanded ? 0.15 : 0), value: expanded)
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                if driver.isHeadphones {
                    ToastRing(label: "", level: state.batteryLeft ?? state.batteryRight, charging: state.chargingLeft, tint: tint, shown: expanded, delay: 0.25)
                } else {
                    ToastRing(label: "L", level: state.batteryLeft, charging: state.chargingLeft, tint: tint, shown: expanded, delay: 0.25)
                    ToastRing(label: "R", level: state.batteryRight, charging: state.chargingRight, tint: tint, shown: expanded, delay: 0.32)
                    if state.batteryCase != nil {
                        ToastRing(label: "Case", level: state.batteryCase, charging: state.chargingCase, tint: tint, shown: expanded, delay: 0.39)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
    }
}

/// The real 3D model, small and spinning.
struct ToastBuds: View {
    let driver: BudsDriver
    @AppStorage private var finishRaw: String
    @AppStorage private var surfaceRaw: String

    init(driver: BudsDriver, address: String) {
        self.driver = driver
        _finishRaw = AppStorage(wrappedValue: driver.defaultLook.finish.rawValue, "finish.\(address)")
        _surfaceRaw = AppStorage(wrappedValue: Surface.standard.rawValue, "surface.\(address)")
    }

    var body: some View {
        var look = driver.defaultLook
        look.finish = Finish(rawValue: finishRaw) ?? look.finish
        look.surface = Surface(rawValue: surfaceRaw) ?? .standard
        return BudsSceneView(look: look, spinning: true).allowsHitTesting(false)
    }
}

struct ToastRing: View {
    let label: String
    let level: Int?
    let charging: Bool
    let tint: Color
    let shown: Bool
    let delay: Double

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.15), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: shown ? CGFloat(level ?? 0) / 100 : 0)
                    .stroke((level ?? 100) <= 15 ? Color.red : (charging ? Color.green : tint),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.9).delay(delay), value: shown)
                    .animation(.easeOut(duration: 0.6), value: level)
                if charging {
                    Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
                } else {
                    Text(level.map { "\($0)" } ?? "–")
                        .font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
            }
            .frame(width: 32, height: 32)
            if !label.isEmpty {
                Text(label).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
        }
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown ? 1 : 0.6)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).delay(delay), value: shown)
    }
}
