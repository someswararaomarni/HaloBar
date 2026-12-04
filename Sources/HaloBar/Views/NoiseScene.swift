import SwiftUI

/// A small living scene that shows what the noise mode does: you in the middle wearing buds, someone
/// talking on the left, wind drifting across. Transparency lets it all in, Noise Cancelling wraps you in
/// a bubble that fades it out, Off is normal listening and Adaptive's bubble breathes.
struct NoiseScene: View {
    let mode: NoiseMode?
    var animating = true
    @Environment(\.budsTheme) private var theme
    @StateObject private var blend = SceneBlend()

    var body: some View {
        VStack(spacing: 4) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !animating)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    blend.step(toward: SceneBlend.target(for: mode), at: t)
                    draw(ctx, size, t)
                } symbols: {
                    Image(systemName: "person.fill").font(.system(size: 36)).foregroundStyle(Color.primary.opacity(0.72)).tag(0)
                    Image(systemName: "person.fill").font(.system(size: 24)).foregroundStyle(Color.secondary.opacity(0.8)).tag(1)
                    Image(systemName: "music.note").font(.system(size: 11, weight: .semibold)).tag(2)
                    Image(systemName: "music.quarternote.3").font(.system(size: 10, weight: .semibold)).tag(3)
                }
            }
            .frame(height: 96)
            Text(Self.caption(mode))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: mode)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.caption(mode))
    }

    static func caption(_ mode: NoiseMode?) -> String {
        switch mode {
        case .anc?: "Outside sound reduced"
        case .ambient?: "Hearing your surroundings"
        case .adaptive?: "Adapting to your surroundings"
        default: "Normal listening"
        }
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        let b = blend.current
        let accent = theme.accent
        let you = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let talker = CGPoint(x: size.width * 0.14, y: size.height * 0.56)
        // Adaptive: the bubble breathes.
        let breathe = b.breathe * (0.5 + 0.5 * sin(t * 1.6))
        let domeR = 36 * (b.dome * (0.85 + 0.15 * (1 - breathe)))
        let domeOpacity = b.dome * (1 - 0.45 * breathe)

        func insideDome(_ p: CGPoint) -> Double {
            guard domeR > 1 else { return 0 }
            let d = hypot(p.x - you.x, p.y - you.y)
            return max(0, min(1, (domeR + 14 - d) / 18))   // 0 outside … 1 well inside the edge
        }

        // Wind streaks drifting right to left.
        for i in 0..<7 {
            let seed = Double(i) * 37.1
            let y = 10 + (seed.truncatingRemainder(dividingBy: 1) + Double(i) / 7) * (size.height - 24)
            let speed = 38 + Double(i % 3) * 14
            let span = size.width + 70
            let x = size.width + 35 - (t * speed + seed * 9).truncatingRemainder(dividingBy: span)
            var path = Path()
            let len = 22 + Double(i % 2) * 10
            for k in 0...8 {
                let px = x + len * Double(k) / 8
                let py = y + sin(px / 14 + t * 2 + seed) * 2.2
                k == 0 ? path.move(to: CGPoint(x: px, y: py)) : path.addLine(to: CGPoint(x: px, y: py))
            }
            let blocked = insideDome(CGPoint(x: x + len / 2, y: y)) * b.block
            let alpha = b.wind * (1 - blocked) * 0.55
            if alpha > 0.02 {
                ctx.stroke(path, with: .color(.secondary.opacity(alpha)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }

        // The other person and their voice waves travelling towards you.
        if let person = ctx.resolveSymbol(id: 1) {
            ctx.draw(person, at: talker)
        }
        for i in 0..<3 {
            let phase = (t * 0.55 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let r = 10 + phase * (you.x - talker.x - 6)
            let mouth = CGPoint(x: talker.x + 6, y: talker.y - 8)
            let tip = CGPoint(x: mouth.x + r, y: mouth.y)
            let blocked = insideDome(tip) * b.block
            let alpha = b.voice * (1 - phase * 0.4) * (1 - blocked) * 0.8
            guard alpha > 0.02 else { continue }
            // Keep each wave about the same length as it spreads, so far waves don't grow huge.
            let half = Angle.radians(min(0.45, 11 / r))
            var arc = Path()
            arc.addArc(center: mouth, radius: r, startAngle: -half, endAngle: half, clockwise: false)
            ctx.stroke(arc, with: .color(accent.opacity(alpha)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }

        // Noise-cancelling bubble around you.
        if domeOpacity > 0.02 {
            let rect = CGRect(x: you.x - domeR, y: you.y - domeR, width: domeR * 2, height: domeR * 2)
            ctx.fill(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(colors: [accent.opacity(0.02), accent.opacity(0.16 * domeOpacity)]),
                center: you, startRadius: 0, endRadius: domeR))
            ctx.stroke(Path(ellipseIn: rect), with: .color(accent.opacity(0.55 * domeOpacity)),
                       style: StrokeStyle(lineWidth: 1.5, dash: b.breathe > 0.5 ? [4, 3] : []))
            // A soft outer glow ring.
            let g = rect.insetBy(dx: -4, dy: -4)
            ctx.stroke(Path(ellipseIn: g), with: .color(accent.opacity(0.15 * domeOpacity)), lineWidth: 4)
        }

        // You, with a bud in each ear.
        if let me = ctx.resolveSymbol(id: 0) {
            ctx.draw(me, at: you)
        }
        let earY = you.y - 11
        for dx in [-9.5, 9.5] {
            let ear = CGPoint(x: you.x + dx, y: earY)
            // Transparency: the ears glow as outside sound comes in.
            if b.earGlow > 0.02 {
                let glow = 7 + 2.5 * sin(t * 4)
                ctx.fill(Path(ellipseIn: CGRect(x: ear.x - glow, y: ear.y - glow, width: glow * 2, height: glow * 2)),
                         with: .radialGradient(Gradient(colors: [accent.opacity(0.7 * b.earGlow), accent.opacity(0)]),
                                               center: ear, startRadius: 0, endRadius: glow))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: ear.x - 3, y: ear.y - 3, width: 6, height: 6)), with: .color(accent))
        }

        // Music notes rising from the buds.
        if b.music > 0.02 {
            for i in 0..<3 {
                let phase = (t * 0.35 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let side: Double = i % 2 == 0 ? -1 : 1
                let p = CGPoint(x: you.x + side * (14 + phase * 16), y: earY - 4 - phase * 34)
                var c = ctx
                c.opacity = b.music * sin(phase * .pi) * 0.9
                if let note = c.resolveSymbol(id: i == 1 ? 3 : 2) { c.draw(note, at: p) }
            }
        }
    }
}

/// Scene parameters, eased towards each mode's targets every frame so mode changes morph smoothly.
final class SceneBlend: ObservableObject {
    struct Values {
        var dome = 0.0, block = 0.0, wind = 0.0, voice = 0.0, music = 0.0, earGlow = 0.0, breathe = 0.0
    }
    var current = Values(wind: 0.6, voice: 0.5, music: 1)
    private var last: Double?

    static func target(for mode: NoiseMode?) -> Values {
        switch mode {
        case .anc?: Values(dome: 1, block: 1, wind: 0.8, voice: 0.8, music: 1, earGlow: 0, breathe: 0)
        case .ambient?: Values(dome: 0, block: 0, wind: 1, voice: 1, music: 0.25, earGlow: 1, breathe: 0)
        case .adaptive?: Values(dome: 1, block: 0.6, wind: 0.9, voice: 0.9, music: 0.8, earGlow: 0.3, breathe: 1)
        default: Values(dome: 0, block: 0, wind: 0.45, voice: 0.35, music: 1, earGlow: 0, breathe: 0)
        }
    }

    func step(toward target: Values, at t: Double) {
        let dt = min(0.1, max(0, t - (last ?? t)))
        last = t
        let k = 1 - exp(-dt * 5)   // about 0.6 s to settle
        func ease(_ a: inout Double, _ b: Double) { a += (b - a) * k }
        ease(&current.dome, target.dome); ease(&current.block, target.block); ease(&current.wind, target.wind)
        ease(&current.voice, target.voice); ease(&current.music, target.music)
        ease(&current.earGlow, target.earGlow); ease(&current.breathe, target.breathe)
    }
}
