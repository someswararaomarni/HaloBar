import SwiftUI

/// Seasonal touches drawn over the battery-card scene: kites at Sankranti, colour at Holi, rain in the
/// monsoon, lamps and fireworks at Diwali, snow and lights in winter, confetti at New Year.
enum Season: String, CaseIterable, Identifiable {
    case none, newYear, sankranti, spring, holi, summer, monsoon, autumn, diwali, winter, christmas
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .newYear: return "New Year"
        case .sankranti: return "Sankranti"
        case .spring: return "Spring"
        case .holi: return "Holi"
        case .summer: return "Summer"
        case .monsoon: return "Monsoon"
        case .autumn: return "Autumn"
        case .diwali: return "Diwali"
        case .winter: return "Winter"
        case .christmas: return "Christmas"
        }
    }

    // Festival days that move each year (the main day; a couple of days around it count).
    private static let holiDays: [Int: (Int, Int)] = [2026: (3, 4), 2027: (3, 22), 2028: (3, 11), 2029: (2, 28), 2030: (3, 19)]
    private static let diwaliDays: [Int: (Int, Int)] = [2026: (11, 8), 2027: (10, 29), 2028: (10, 17), 2029: (11, 5), 2030: (10, 26)]

    /// The season for a date.
    static func on(_ date: Date, calendar: Calendar = .current) -> Season {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let y = c.year!, m = c.month!, d = c.day!
        func near(_ table: [Int: (Int, Int)], before: Int, after: Int) -> Bool {
            guard let (fm, fd) = table[y],
                  let festival = calendar.date(from: DateComponents(year: y, month: fm, day: fd)) else { return false }
            let days = calendar.dateComponents([.day], from: festival, to: calendar.startOfDay(for: date)).day ?? 99
            return days >= -before && days <= after
        }
        if (m == 12 && d == 31) || (m == 1 && d <= 2) { return .newYear }
        if m == 1, (12...16).contains(d) { return .sankranti }
        if near(holiDays, before: 2, after: 1) { return .holi }
        if near(diwaliDays, before: 3, after: 2) { return .diwali }
        if m == 12, (20...26).contains(d) { return .christmas }
        switch m {
        case 12, 1: return .winter
        case 2, 3: return .spring
        case 4, 5: return .summer
        case 6, 7, 8, 9: return .monsoon
        default: return .autumn   // October and November
        }
    }

    /// What the setting asks for: "auto" follows the date, "off" shows nothing.
    static var current: Season {
        let raw = UserDefaults.standard.string(forKey: "seasonalScene") ?? "auto"
        if raw == "auto" { return on(.now) }
        return Season(rawValue: raw) ?? .none
    }
}

/// Draws the season over a scene. Sits on top of the scene and lets clicks through.
struct SeasonOverlay: View {
    var animating = true
    @AppStorage("seasonalScene") private var setting = "auto"

    var body: some View {
        let season = setting == "auto" ? Season.on(.now) : (Season(rawValue: setting) ?? .none)
        if season != .none {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !animating)) { tl in
                Canvas { ctx, size in
                    SeasonDrawing(c: ctx, size: size, t: tl.date.timeIntervalSinceReferenceDate).draw(season)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct SeasonDrawing {
    let c: GraphicsContext
    let size: CGSize
    let t: Double
    var w: Double { size.width }
    var h: Double { size.height }

    /// A steady pseudo-random number in 0..<1 for particle i.
    func r(_ i: Int, _ salt: Int = 0) -> Double {
        var x = UInt64(i &* 2_654_435_761 &+ salt &* 40_503 &+ 17)
        x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
        return Double(x % 10_000) / 10_000
    }

    func dot(_ x: Double, _ y: Double, _ radius: Double, _ color: Color) {
        c.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
    }

    func draw(_ s: Season) {
        switch s {
        case .none: break
        case .newYear: fireworks(count: 2, palette: [.yellow, .pink, .cyan]); confetti()
        case .sankranti: kites()
        case .spring: falling(count: 14, colors: [.pink.opacity(0.8), .white.opacity(0.9)], petal: true, speed: 14)
        case .holi: holiPuffs()
        case .summer: sun()
        case .monsoon: rain()
        case .autumn: falling(count: 12, colors: [.orange, .brown, .yellow.opacity(0.9)], petal: false, speed: 18)
        case .diwali: fireworks(count: 3, palette: [.orange, .yellow, .pink]); diyas()
        case .winter: snow(count: 34)
        case .christmas: snow(count: 26); lights()
        }
    }

    // MARK: Pieces

    func snow(count: Int) {
        for i in 0..<count {
            let speed = 8 + r(i) * 14
            let y = (r(i, 1) * (h + 10) + t * speed).truncatingRemainder(dividingBy: h + 10) - 5
            let x = r(i, 2) * w + sin(t * 0.8 + Double(i)) * 6
            dot(x, y, 1 + r(i, 3) * 1.6, .white.opacity(0.9))
        }
    }

    func rain() {
        var p = Path()
        for i in 0..<40 {
            let speed = 110 + r(i) * 60
            let y = (r(i, 1) * (h + 20) + t * speed).truncatingRemainder(dividingBy: h + 20) - 10
            let x = (r(i, 2) * (w + 30) - y * 0.18)
            p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x - 2, y: y + 9))
        }
        c.stroke(p, with: .color(.blue.opacity(0.45)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        // Ripples where drops land along the bottom.
        for i in 0..<4 {
            let phase = (t * 0.9 + r(i, 4)).truncatingRemainder(dividingBy: 1)
            let x = r(i, 5) * w, y = h - 4
            let rw = 4 + phase * 14
            c.stroke(Path(ellipseIn: CGRect(x: x - rw, y: y - rw * 0.25, width: rw * 2, height: rw * 0.5)),
                     with: .color(.blue.opacity(0.35 * (1 - phase))), lineWidth: 1)
        }
    }

    func falling(count: Int, colors: [Color], petal: Bool, speed: Double) {
        for i in 0..<count {
            let v = speed * (0.7 + r(i) * 0.6)
            let y = (r(i, 1) * (h + 16) + t * v).truncatingRemainder(dividingBy: h + 16) - 8
            let x = r(i, 2) * w + sin(t * 1.3 + Double(i)) * 10
            var g = c
            g.translateBy(x: x, y: y)
            g.rotate(by: .radians(t * (0.8 + r(i, 3)) + Double(i)))
            let col = colors[i % colors.count]
            if petal {
                g.fill(Path(ellipseIn: CGRect(x: -3, y: -1.6, width: 6, height: 3.2)), with: .color(col))
            } else {
                var leaf = Path()
                leaf.move(to: CGPoint(x: -4, y: 0))
                leaf.addQuadCurve(to: CGPoint(x: 4, y: 0), control: CGPoint(x: 0, y: -4))
                leaf.addQuadCurve(to: CGPoint(x: -4, y: 0), control: CGPoint(x: 0, y: 4))
                g.fill(leaf, with: .color(col.opacity(0.85)))
            }
        }
    }

    func sun() {
        let cx = w - 26, cy = 22.0
        let pulse = 1 + 0.06 * sin(t * 2)
        c.fill(Path(ellipseIn: CGRect(x: cx - 22 * pulse, y: cy - 22 * pulse, width: 44 * pulse, height: 44 * pulse)),
               with: .color(.yellow.opacity(0.18)))
        dot(cx, cy, 11, .orange.opacity(0.9))
        var rays = Path()
        for k in 0..<10 {
            let a = Double(k) / 10 * 2 * .pi + t * 0.3
            rays.move(to: CGPoint(x: cx + cos(a) * 15, y: cy + sin(a) * 15))
            rays.addLine(to: CGPoint(x: cx + cos(a) * 21, y: cy + sin(a) * 21))
        }
        c.stroke(rays, with: .color(.orange.opacity(0.8)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
    }

    func kites() {
        let colors: [Color] = [.red, .orange, .purple]
        for i in 0..<3 {
            let bx = w * (0.18 + Double(i) * 0.3) + sin(t * 0.7 + Double(i) * 2) * 10
            let by = 14 + Double(i % 2) * 10 + cos(t * 0.9 + Double(i)) * 5
            var g = c
            g.translateBy(x: bx, y: by)
            g.rotate(by: .degrees(sin(t * 1.4 + Double(i)) * 12))
            var k = Path()
            k.move(to: CGPoint(x: 0, y: -9)); k.addLine(to: CGPoint(x: 8, y: 0))
            k.addLine(to: CGPoint(x: 0, y: 11)); k.addLine(to: CGPoint(x: -8, y: 0)); k.closeSubpath()
            g.fill(k, with: .color(colors[i].opacity(0.85)))
            var cross = Path()
            cross.move(to: CGPoint(x: 0, y: -9)); cross.addLine(to: CGPoint(x: 0, y: 11))
            cross.move(to: CGPoint(x: -8, y: 0)); cross.addLine(to: CGPoint(x: 8, y: 0))
            g.stroke(cross, with: .color(.white.opacity(0.6)), lineWidth: 0.7)
            // Tail and string.
            var tail = Path()
            tail.move(to: CGPoint(x: 0, y: 11))
            tail.addCurve(to: CGPoint(x: 2, y: 22), control1: CGPoint(x: 5, y: 15), control2: CGPoint(x: -4, y: 18))
            g.stroke(tail, with: .color(colors[i].opacity(0.7)), lineWidth: 1)
            var line = Path()
            line.move(to: CGPoint(x: bx, y: by + 11))
            line.addQuadCurve(to: CGPoint(x: bx - 30 + Double(i) * 20, y: h + 4), control: CGPoint(x: bx + 16, y: h * 0.6))
            c.stroke(line, with: .color(.secondary.opacity(0.35)), lineWidth: 0.6)
        }
    }

    func holiPuffs() {
        let colors: [Color] = [.pink, .yellow, .green, .blue, .orange, .purple]
        for i in 0..<6 {
            let period = 2.6 + r(i) * 1.4
            let phase = ((t + r(i, 1) * period) / period).truncatingRemainder(dividingBy: 1)
            let x = w * (0.08 + r(i, 2) * 0.84), y = h * (0.2 + r(i, 3) * 0.5)
            let rad = 4 + phase * 22
            c.fill(Path(ellipseIn: CGRect(x: x - rad, y: y - rad, width: rad * 2, height: rad * 2)),
                   with: .color(colors[i].opacity(0.32 * (1 - phase))))
            for k in 0..<5 {
                let a = Double(k) * 1.26 + Double(i)
                dot(x + cos(a) * rad * 0.9, y + sin(a) * rad * 0.9, 1.4, colors[(i + k) % 6].opacity(0.6 * (1 - phase)))
            }
        }
    }

    func fireworks(count: Int, palette: [Color]) {
        for i in 0..<count {
            let period = 2.2 + Double(i) * 0.5
            let phase = ((t + Double(i) * 0.9) / period).truncatingRemainder(dividingBy: 1)
            let cycle = Int((t + Double(i) * 0.9) / period)
            let x = w * (0.15 + r(cycle * 7 + i, 1) * 0.7), y = h * (0.18 + r(cycle * 7 + i, 2) * 0.22)
            let col = palette[(cycle + i) % palette.count]
            if phase < 0.25 {
                // Rising trail.
                let p = phase / 0.25
                dot(x, h - (h - y) * p, 1.2, col.opacity(0.8))
            } else {
                let p = (phase - 0.25) / 0.75
                for k in 0..<14 {
                    let a = Double(k) / 14 * 2 * .pi
                    let d = 4 + p * 22
                    dot(x + cos(a) * d, y + sin(a) * d + p * p * 6, 1.3, col.opacity(1 - p))
                }
            }
        }
    }

    func confetti() {
        let colors: [Color] = [.pink, .yellow, .cyan, .green, .orange]
        for i in 0..<22 {
            let y = (r(i, 1) * (h + 10) + t * (20 + r(i) * 20)).truncatingRemainder(dividingBy: h + 10) - 5
            let x = r(i, 2) * w + sin(t * 2 + Double(i)) * 5
            var g = c
            g.translateBy(x: x, y: y)
            g.rotate(by: .radians(t * 3 + Double(i)))
            g.fill(Path(CGRect(x: -2, y: -1, width: 4, height: 2)), with: .color(colors[i % colors.count]))
        }
    }

    /// Little clay lamps along the bottom with flickering flames.
    func diyas() {
        let n = 5
        for i in 0..<n {
            let x = w * (Double(i) + 0.5) / Double(n), y = h - 6
            var bowl = Path()
            bowl.move(to: CGPoint(x: x - 7, y: y - 3))
            bowl.addQuadCurve(to: CGPoint(x: x + 7, y: y - 3), control: CGPoint(x: x, y: y + 6))
            bowl.closeSubpath()
            c.fill(bowl, with: .color(.brown.opacity(0.9)))
            let flick = 1 + 0.15 * sin(t * 11 + Double(i) * 1.7)
            c.fill(Path(ellipseIn: CGRect(x: x - 7, y: y - 15, width: 14, height: 14)), with: .color(.orange.opacity(0.18)))
            var flame = Path()
            flame.move(to: CGPoint(x: x, y: y - 4 - 8 * flick))
            flame.addQuadCurve(to: CGPoint(x: x, y: y - 3), control: CGPoint(x: x + 3.5, y: y - 5))
            flame.addQuadCurve(to: CGPoint(x: x, y: y - 4 - 8 * flick), control: CGPoint(x: x - 3.5, y: y - 5))
            c.fill(flame, with: .color(.orange))
        }
    }

    /// A string of twinkling lights across the top.
    func lights() {
        var wire = Path()
        wire.move(to: CGPoint(x: 0, y: 6))
        let n = 9
        for i in 1...n {
            let x = w * Double(i) / Double(n)
            wire.addQuadCurve(to: CGPoint(x: x, y: 6), control: CGPoint(x: x - w / Double(n) / 2, y: 14))
        }
        c.stroke(wire, with: .color(.secondary.opacity(0.5)), lineWidth: 0.8)
        let colors: [Color] = [.red, .green, .yellow, .blue]
        for i in 0..<n {
            let x = w * (Double(i) + 0.5) / Double(n)
            let on = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 3 + Double(i) * 1.9))
            dot(x, 11, 3.5, colors[i % 4].opacity(0.25 * on))
            dot(x, 11, 1.8, colors[i % 4].opacity(on))
        }
    }
}
