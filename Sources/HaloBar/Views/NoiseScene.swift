import SwiftUI

/// The illustrated scene at the top of the battery card. It picks itself from what the buds report:
/// listening (sitting in a room, then walking outside, with outside sound handled by the noise mode),
/// buds charging in the open case, the case charging on a cable, or one bud in while the other charges.
struct HeroScene: View {
    let state: BudsState
    let mode: NoiseMode?
    var animating = true
    @Environment(\.budsTheme) private var theme
    @StateObject private var blend = SceneBlend()

    enum Kind: Equatable { case listening, budsInCase, caseCable, oneCharging(left: Bool) }

    /// Which scene fits what the buds report.
    static func kind(_ s: BudsState) -> Kind {
        let wearing = [s.wearLeft, s.wearRight].filter { $0 == .wearing }.count
        if wearing == 1 {
            let leftCharging = s.wearRight == .wearing
            if (leftCharging ? s.chargingLeft : s.chargingRight) || (leftCharging ? s.wearLeft : s.wearRight) == .inCase {
                return .oneCharging(left: leftCharging)
            }
        }
        if wearing == 0 {
            if s.chargingLeft || s.chargingRight || (s.wearLeft == .inCase && s.wearRight == .inCase) { return .budsInCase }
            if s.chargingCase, s.wearLeft != .unknown || s.wearRight != .unknown { return .caseCable }
        }
        return .listening
    }

    static func caption(_ kind: Kind, _ mode: NoiseMode?) -> String {
        switch kind {
        case .budsInCase: "Charging in the case"
        case .caseCable: "Case charging"
        case .oneCharging(let left): "Listening with your \(left ? "right" : "left") bud · \(left ? "left" : "right") charging"
        case .listening: NoiseScene.caption(mode)
        }
    }

    var body: some View {
        let kind = Self.kind(state)
        VStack(spacing: 2) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !animating)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    blend.step(toward: SceneBlend.target(for: mode, kind: kind, t: t), at: t)
                    // Everything is drawn in a 312 × 150 design space, scaled to fit.
                    let s = min(size.width / 312, size.height / 150)
                    var c = ctx
                    c.translateBy(x: (size.width - 312 * s) / 2, y: (size.height - 150 * s) / 2)
                    c.scaleBy(x: s, y: s)
                    SceneDrawing(c: c, b: blend.current, t: t, accent: theme.accent).draw()
                } symbols: {
                    Image(systemName: "music.note").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).tag(0)
                    Image(systemName: "bolt.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(theme.accent).tag(1)
                }
            }
            .frame(height: PanelMetrics.compact ? 86 : 104)
            .overlay(SeasonOverlay(animating: animating))
            Text(Self.caption(kind, mode))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: Self.caption(kind, mode))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.caption(kind, mode))
    }
}

enum NoiseScene {
    static func caption(_ mode: NoiseMode?) -> String {
        switch mode {
        case .anc?: "Outside sound reduced"
        case .ambient?: "Hearing your surroundings"
        case .adaptive?: "Adapting to your surroundings"
        default: "Normal listening"
        }
    }
}

/// Scene weights and noise parameters, eased every frame so changes morph instead of jumping.
final class SceneBlend: ObservableObject {
    struct Values {
        // Which scene is showing.
        var room = 1.0, walk = 0.0, inCase = 0.0, cable = 0.0, one = 0.0, oneLeft = 0.0
        // How outside sound is treated.
        var dome = 0.0, block = 0.0, wind = 0.6, voice = 0.5, music = 1.0, earGlow = 0.0, breathe = 0.0
    }
    var current = Values()
    private var last: Double?

    static func target(for mode: NoiseMode?, kind: HeroScene.Kind, t: Double) -> Values {
        var v: Values
        switch mode {
        case .anc?: v = Values(dome: 1, block: 1, wind: 0.8, voice: 0.8, music: 1, earGlow: 0, breathe: 0)
        case .ambient?: v = Values(dome: 0, block: 0, wind: 1, voice: 1, music: 0.25, earGlow: 1, breathe: 0)
        case .adaptive?: v = Values(dome: 1, block: 0.6, wind: 0.9, voice: 0.9, music: 0.8, earGlow: 0.3, breathe: 1)
        default: v = Values(dome: 0, block: 0, wind: 0.45, voice: 0.35, music: 1, earGlow: 0, breathe: 0)
        }
        let walking = Int(t / 6) % 2 == 1   // sit for 6 s, walk for 6 s
        v.room = 0; v.walk = 0
        switch kind {
        case .listening: if walking { v.walk = 1 } else { v.room = 1 }
        case .budsInCase: v.inCase = 1
        case .caseCable: v.cable = 1
        case .oneCharging(let left): v.one = 1; v.oneLeft = left ? 1 : 0
        }
        return v
    }

    func step(toward target: Values, at t: Double) {
        let dt = min(0.1, max(0, t - (last ?? t)))
        last = t
        let k = 1 - exp(-dt * 5)
        func ease(_ a: inout Double, _ b: Double) { a += (b - a) * k }
        ease(&current.room, target.room); ease(&current.walk, target.walk); ease(&current.inCase, target.inCase)
        ease(&current.cable, target.cable); ease(&current.one, target.one); ease(&current.oneLeft, target.oneLeft)
        ease(&current.dome, target.dome); ease(&current.block, target.block); ease(&current.wind, target.wind)
        ease(&current.voice, target.voice); ease(&current.music, target.music)
        ease(&current.earGlow, target.earGlow); ease(&current.breathe, target.breathe)
    }
}

/// Draws one frame of the scene in the 312 × 150 design space.
private struct SceneDrawing {
    let c: GraphicsContext
    let b: SceneBlend.Values
    let t: Double
    let accent: Color

    var ink: Color { .primary.opacity(0.75) }
    var muted: Color { .secondary.opacity(0.55) }
    var listening: Double { b.room + b.walk }

    func layer(_ alpha: Double, _ body: (GraphicsContext) -> Void) {
        guard alpha > 0.01 else { return }
        var l = c
        l.opacity = alpha
        body(l)
    }

    func rr(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    func draw() {
        layer(b.room) { room($0) }
        layer(b.walk) { street($0) }
        layer(listening) { listener($0) }
        layer(b.inCase) { chargingCase($0, buds: (true, true), cable: false) }
        layer(b.cable) { chargingCase($0, buds: (false, false), cable: true) }
        layer(b.one) { oneCharging($0) }
    }

    // MARK: Listening

    func room(_ g: GraphicsContext) {
        let window = CGRect(x: 208, y: 10, width: 70, height: 52)
        g.stroke(Path(roundedRect: window, cornerRadius: 4), with: .color(muted), lineWidth: 1.5)
        var bars = Path()
        bars.move(to: CGPoint(x: 243, y: 10)); bars.addLine(to: CGPoint(x: 243, y: 62))
        bars.move(to: CGPoint(x: 208, y: 36)); bars.addLine(to: CGPoint(x: 278, y: 36))
        g.stroke(bars, with: .color(muted), lineWidth: 1)
        // Desk at elbow height in front of you, laptop on it, chair under you.
        g.fill(rr(156, 88, 96, 6, 3), with: .color(muted))
        g.fill(rr(240, 94, 4, 46, 1), with: .color(muted))
        var lap = Path()
        lap.move(to: CGPoint(x: 176, y: 88)); lap.addLine(to: CGPoint(x: 206, y: 88))
        lap.move(to: CGPoint(x: 206, y: 88)); lap.addLine(to: CGPoint(x: 214, y: 66))
        g.stroke(lap, with: .color(.secondary), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        g.fill(rr(116, 100, 32, 6, 3), with: .color(.secondary))   // seat
        g.fill(rr(112, 68, 6, 38, 3), with: .color(.secondary))    // back
        g.fill(rr(130, 106, 4, 34, 1), with: .color(.secondary))   // leg
        talker(g, at: CGPoint(x: 26, y: 80))
    }

    func street(_ g: GraphicsContext) {
        var ground = Path()
        ground.move(to: CGPoint(x: 0, y: 140)); ground.addLine(to: CGPoint(x: 312, y: 140))
        g.stroke(ground, with: .color(muted), lineWidth: 1.5)
        let tx = 312 - (t * 30).truncatingRemainder(dividingBy: 360)                       // tree drifting past
        g.fill(rr(tx, 96, 4, 44, 1), with: .color(muted))
        g.stroke(Path(ellipseIn: CGRect(x: tx - 14, y: 72, width: 32, height: 32)), with: .color(muted), lineWidth: 1.5)
        let cx = 312 - (t * 90).truncatingRemainder(dividingBy: 420)                       // car
        g.stroke(rr(cx, 114, 54, 18, 6), with: .color(.secondary), lineWidth: 1.5)
        g.stroke(rr(cx + 10, 104, 30, 12, 4), with: .color(.secondary), lineWidth: 1.5)
        for wx in [12.0, 42] { g.fill(Path(ellipseIn: CGRect(x: cx + wx - 5, y: 129, width: 10, height: 10)), with: .color(.secondary)) }
        talker(g, at: CGPoint(x: 40, y: 80))
    }

    func talker(_ g: GraphicsContext, at p: CGPoint) {
        g.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(muted))
        g.fill(rr(p.x - 10, p.y + 12, 20, 42, 9), with: .color(muted))
    }

    func listener(_ g: GraphicsContext) {
        let walk = b.walk / max(listening, 0.001)
        let bob = walk * abs(sin(t * 5)) * 2
        let head = CGPoint(x: 138 + 2 * walk, y: 50 - bob)
        let breathe = b.breathe * (0.5 + 0.5 * sin(t * 1.6))
        let r = 46 * b.dome * (0.85 + 0.15 * (1 - breathe))
        func inside(_ p: CGPoint) -> Double {
            guard r > 2 else { return 0 }
            return max(0, min(1, (r + 14 - hypot(p.x - head.x, p.y - head.y)) / 16))
        }

        // Wind drifting past.
        for i in 0..<6 {
            let y = 14 + Double(i) * 20 + Double(i % 2) * 6, speed = 40 + Double(i % 3) * 16
            let x = 330 - (t * speed + Double(i) * 53).truncatingRemainder(dividingBy: 380)
            var p = Path()
            for k in 0...8 {
                let px = x + 28 * Double(k) / 8, py = y + sin(px / 14 + t * 2) * 2.4
                k == 0 ? p.move(to: CGPoint(x: px, y: py)) : p.addLine(to: CGPoint(x: px, y: py))
            }
            let a = 0.55 * b.wind * (1 - inside(CGPoint(x: x + 14, y: y)) * b.block)
            if a > 0.02 { g.stroke(p, with: .color(.secondary.opacity(a)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round)) }
        }
        // The other person's voice travelling towards you.
        let src = CGPoint(x: 26 + 14 * walk + 12, y: 76)
        for i in 0..<3 {
            let f = (t * 0.55 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let rad = 10 + f * (head.x - src.x - 8), half = Angle.radians(min(0.45, 11 / rad))
            let a = 0.85 * b.voice * (1 - f * 0.4) * (1 - inside(CGPoint(x: src.x + rad, y: src.y)) * b.block)
            guard a > 0.02 else { continue }
            var arc = Path()
            arc.addArc(center: src, radius: rad, startAngle: -half, endAngle: half, clockwise: false)
            g.stroke(arc, with: .color(accent.opacity(a)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
        // Noise-cancelling bubble.
        let domeA = b.dome * (1 - 0.4 * breathe)
        if domeA > 0.02, r > 2 {
            let rect = CGRect(x: head.x - r, y: head.y - r, width: r * 2, height: r * 2)
            g.fill(Path(ellipseIn: rect), with: .color(accent.opacity(0.09 * domeA)))
            g.stroke(Path(ellipseIn: rect), with: .color(accent.opacity(0.7 * domeA)),
                     style: StrokeStyle(lineWidth: 1.5, dash: b.breathe > 0.5 ? [5, 4] : []))
        }
        // You: sitting at the desk, or walking.
        layer2(g, 1 - walk) { s in
            s.fill(rr(126, 64, 22, 38, 10), with: .color(ink))
            var legs = Path()   // thigh along the seat, shin down under the desk
            legs.move(to: CGPoint(x: 134, y: 98)); legs.addLine(to: CGPoint(x: 164, y: 98)); legs.addLine(to: CGPoint(x: 166, y: 138))
            s.stroke(legs, with: .color(ink), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            var arm = Path()   // forearm resting on the desk, typing
            let tap = sin(t * 9) * 1.2
            arm.move(to: CGPoint(x: 140, y: 74)); arm.addLine(to: CGPoint(x: 156, y: 86)); arm.addLine(to: CGPoint(x: 180, y: 85 + tap))
            s.stroke(arm, with: .color(ink), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        }
        layer2(g, walk) { s in
            s.fill(rr(129, 66 - bob, 22, 40, 10), with: .color(ink))
            let swing = sin(t * 5) * 0.35
            for a in [swing, -swing] {
                var leg = Path()
                leg.move(to: CGPoint(x: 140, y: 102 - bob))
                leg.addLine(to: CGPoint(x: 140 + sin(a) * 36, y: 102 - bob + cos(a) * 36))
                s.stroke(leg, with: .color(ink), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }
            var arm = Path()
            arm.move(to: CGPoint(x: 140, y: 74 - bob)); arm.addLine(to: CGPoint(x: 140 - sin(swing) * 24, y: 74 - bob + cos(swing) * 24))
            s.stroke(arm, with: .color(ink), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
        g.fill(Path(ellipseIn: CGRect(x: head.x - 13, y: head.y - 13, width: 26, height: 26)), with: .color(ink))
        let ear = CGPoint(x: head.x - 5, y: head.y + 1)
        if b.earGlow > 0.02 {
            let gr = b.earGlow * (7 + 2.5 * sin(t * 4))
            g.fill(Path(ellipseIn: CGRect(x: ear.x - gr, y: ear.y - gr, width: gr * 2, height: gr * 2)), with: .color(accent.opacity(0.35)))
        }
        g.fill(rr(ear.x - 3.5, ear.y - 4.5, 7, 9, 3.5), with: .color(accent))
        notes(g, from: head, amount: b.music)
    }

    func layer2(_ g: GraphicsContext, _ alpha: Double, _ body: (GraphicsContext) -> Void) {
        guard alpha > 0.01 else { return }
        var l = g
        l.opacity = alpha
        body(l)
    }

    func notes(_ g: GraphicsContext, from head: CGPoint, amount: Double) {
        guard amount > 0.02 else { return }
        for i in 0..<3 {
            let f = (t * 0.35 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let side: Double = i % 2 == 0 ? -1 : 1
            var n = g
            n.opacity = amount * sin(f * .pi) * 0.9
            if let note = n.resolveSymbol(id: 0) {
                n.draw(note, at: CGPoint(x: head.x + side * (16 + f * 18), y: head.y - 10 - f * 34))
            }
        }
    }

    // MARK: Charging

    var pulse: Double { 0.5 + 0.5 * sin(t * 3) }

    /// The case on a table; `buds` says which buds sit in it (and charge), `cable` plugs it in.
    func chargingCase(_ g: GraphicsContext, buds: (Bool, Bool), cable: Bool, at x0: Double = 128) {
        g.fill(rr(40, 116, 232, 6, 3), with: .color(muted))
        let open = buds.0 || buds.1
        if cable {
            var wire = Path()
            wire.move(to: CGPoint(x: 312, y: 100))
            wire.addCurve(to: CGPoint(x: x0 + 86, y: 92), control1: CGPoint(x: 270, y: 100), control2: CGPoint(x: x0 + 134, y: 92))
            g.stroke(wire, with: .color(.secondary), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            g.fill(rr(x0 + 70, 87, 16, 10, 2), with: .color(.secondary))
            for i in 0..<3 {   // energy travelling along the cable
                let f = (t * 0.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let p = cubic(CGPoint(x: 312, y: 100), CGPoint(x: 270, y: 100), CGPoint(x: x0 + 134, y: 92), CGPoint(x: x0 + 86, y: 92), f)
                g.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(accent.opacity(sin(f * .pi))))
            }
        }
        g.stroke(rr(x0, 84, 70, 32, 14), with: .color(ink), lineWidth: 2)
        var lid = Path()
        lid.move(to: CGPoint(x: x0, y: 84))
        lid.addQuadCurve(to: CGPoint(x: x0 + 70, y: 84), control: CGPoint(x: x0 + 35, y: open ? 58 : 84))
        g.stroke(lid, with: .color(ink), lineWidth: 2)
        let budX = [x0 + 18, x0 + 43]
        for (i, present) in [buds.0, buds.1].enumerated() where present {
            g.fill(rr(budX[i], 74, 9, 16, 4.5), with: .color(accent))
            for k in 0..<4 {   // sparks rising into the charging bud
                let f = (t * 0.7 + Double(k) / 4 + Double(i) * 0.12).truncatingRemainder(dividingBy: 1)
                let sx = budX[i] + 4.5 + Double((k * 7) % 5 - 2)
                g.fill(Path(ellipseIn: CGRect(x: sx - 2, y: 116 - f * 34 - 2, width: 4, height: 4)), with: .color(accent.opacity(sin(f * .pi) * 0.9)))
            }
        }
        let led = CGPoint(x: x0 + 35, y: 108)
        let gr = 6 + 4 * pulse
        g.fill(Path(ellipseIn: CGRect(x: led.x - gr, y: led.y - gr, width: gr * 2, height: gr * 2)), with: .color(accent.opacity(0.15 + 0.25 * pulse)))
        g.fill(Path(ellipseIn: CGRect(x: led.x - 3, y: led.y - 3, width: 6, height: 6)), with: .color(accent))
        var boltLayer = g
        boltLayer.opacity = 0.4 + 0.6 * pulse
        if let bolt = boltLayer.resolveSymbol(id: 1) {
            boltLayer.draw(bolt, at: CGPoint(x: x0 + 35, y: 42 - 3 * pulse))
        }
    }

    func oneCharging(_ g: GraphicsContext) {
        let leftCharging = b.oneLeft > 0.5
        // The listener on the left, one bud in.
        let head = CGPoint(x: 70, y: 50)
        g.fill(rr(54, 66, 22, 34, 10), with: .color(ink))
        var legs = Path()
        legs.move(to: CGPoint(x: 60, y: 96)); legs.addLine(to: CGPoint(x: 92, y: 96)); legs.addLine(to: CGPoint(x: 92, y: 116))
        g.stroke(legs, with: .color(ink), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
        g.fill(Path(ellipseIn: CGRect(x: head.x - 13, y: head.y - 13, width: 26, height: 26)), with: .color(ink))
        g.fill(rr(head.x - 8.5, head.y - 3.5, 7, 9, 3.5), with: .color(accent))
        notes(g, from: head, amount: 1)
        // The other bud charging in the case beside them.
        chargingCase(g, buds: (leftCharging, !leftCharging), cable: false, at: 160)
    }

    func cubic(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ u: Double) -> CGPoint {
        let v = 1 - u
        let a = v * v * v, b2 = 3 * v * v * u, c2 = 3 * v * u * u, d = u * u * u
        return CGPoint(x: a * p0.x + b2 * p1.x + c2 * p2.x + d * p3.x, y: a * p0.y + b2 * p1.y + c2 * p2.y + d * p3.y)
    }
}
