import AppKit
import Foundation

/// Short sounds for buds events, synthesised in code (no recorded or borrowed audio).
enum SoundTheme: String, CaseIterable, Identifiable {
    case off, soft, hero, thunder, cosmic, arcade
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return "Off"
        case .soft: return "Soft"
        case .hero: return "Hero"
        case .thunder: return "Thunder"
        case .cosmic: return "Cosmic"
        case .arcade: return "Arcade"
        }
    }
    var caption: String {
        switch self {
        case .off: return "No sounds"
        case .soft: return "Gentle chimes"
        case .hero: return "Big-screen brass fanfares"
        case .thunder: return "Rumbles, cracks and shimmer"
        case .cosmic: return "Warps, hums and sonar pings"
        case .arcade: return "8-bit power-ups and blips"
        }
    }
}

enum SoundEvent: String, CaseIterable, Identifiable {
    case connect, disconnect, charged, low
    var id: String { rawValue }
    var title: String {
        switch self {
        case .connect: return "Connect"
        case .disconnect: return "Disconnect"
        case .charged: return "Charged"
        case .low: return "Low"
        }
    }
}

enum SoundThemes {
    static var theme: SoundTheme {
        SoundTheme(rawValue: UserDefaults.standard.string(forKey: "soundTheme") ?? "") ?? .soft
    }
    static var volume: Float {
        Float(UserDefaults.standard.object(forKey: "soundVolume") as? Double ?? 0.6)
    }

    private static var cache: [String: Data] = [:]
    private static var playing: NSSound?

    /// Plays the event's sound in the chosen theme (or a given one, for previews).
    static func play(_ event: SoundEvent, theme override: SoundTheme? = nil) {
        let t = override ?? theme
        guard t != .off else { return }
        let key = t.rawValue + "." + event.rawValue
        let data = cache[key] ?? wav(Synth.render(t, event))
        cache[key] = data
        playing?.stop()
        let s = NSSound(data: data)
        s?.volume = volume
        s?.play()
        playing = s
    }

    /// Diagnostics: writes every sound as a WAV file.
    static func export(to dir: String) {
        for t in SoundTheme.allCases where t != .off {
            for e in SoundEvent.allCases {
                try? wav(Synth.render(t, e)).write(to: URL(fileURLWithPath: "\(dir)/\(t.rawValue)-\(e.rawValue).wav"))
            }
        }
    }

    /// 16-bit mono WAV.
    static func wav(_ samples: [Float], rate: Int = Synth.rate) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(bytes)
        for s in samples {
            let v = Int16(max(-1, min(1, s)) * 32_000)
            u16(UInt16(bitPattern: v))
        }
        return d
    }
}

/// A tiny synthesiser: tones, noise and filters mixed onto a timeline.
enum Synth {
    static let rate = 44_100
    enum Wave { case sine, square, saw, triangle }

    struct Track {
        var buf: [Float]
        init(_ seconds: Double) { buf = Array(repeating: 0, count: Int(seconds * Double(Synth.rate))) }

        /// A note that can glide from one pitch to another, with attack/release, vibrato and a low-pass.
        mutating func tone(_ f0: Double, to f1: Double? = nil, at start: Double, dur: Double, wave: Wave = .sine,
                           vol: Float = 0.4, attack: Double = 0.01, release: Double = 0.1,
                           vibrato: Double = 0, cutoff: Double? = nil, detune: Double = 0) {
            let n0 = Int(start * Double(rate)), n = Int(dur * Double(rate))
            var phase = 0.0, phase2 = 0.0, lp: Float = 0
            let a = cutoff.map { Float(1 - exp(-2 * .pi * $0 / Double(rate))) }
            for i in 0..<n where n0 + i < buf.count {
                let t = Double(i) / Double(rate)
                let p = t / dur
                var f = f1.map { f0 * pow($0 / f0, p) } ?? f0
                if vibrato > 0 { f *= 1 + 0.006 * sin(2 * .pi * vibrato * t) }
                phase += f / Double(rate)
                phase2 += f * (1 + detune) / Double(rate)
                var s = Synth.osc(wave, phase)
                if detune != 0 { s = (s + Synth.osc(wave, phase2)) * 0.5 }
                if let a { lp += a * (s - lp); s = lp }
                let env = min(1, t / attack) * min(1, max(0, (dur - t) / release))
                buf[n0 + i] += s * vol * Float(env)
            }
        }

        /// Noise burst: white (bright) or brown (rumbly), with a low-pass that can sweep.
        mutating func noise(at start: Double, dur: Double, vol: Float = 0.3, brown: Bool = false,
                            cutoff: Double = 8000, cutoffTo: Double? = nil, attack: Double = 0.005, release: Double = 0.2) {
            let n0 = Int(start * Double(rate)), n = Int(dur * Double(rate))
            var lp: Float = 0, br: Float = 0
            var seed: UInt32 = 0x1234_5678
            for i in 0..<n where n0 + i < buf.count {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                var w = Float(seed >> 8) / Float(1 << 24) * 2 - 1
                if brown { br = (br + 0.02 * w) * 0.995; w = br * 6 }
                let t = Double(i) / Double(rate), p = t / dur
                let fc = cutoffTo.map { cutoff * pow($0 / cutoff, p) } ?? cutoff
                let a = Float(1 - exp(-2 * .pi * fc / Double(rate)))
                lp += a * (w - lp)
                let env = min(1, t / attack) * min(1, max(0, (dur - t) / release))
                buf[n0 + i] += lp * vol * Float(env)
            }
        }

        /// Adds fading repeats, like a room or a canyon.
        mutating func echo(delay: Double, feedback: Float, repeats: Int = 3) {
            let d = Int(delay * Double(rate))
            let dry = buf
            var g = feedback
            for r in 1...repeats {
                for i in 0..<dry.count where i + d * r < buf.count { buf[i + d * r] += dry[i] * g }
                g *= feedback
            }
        }

        /// Scales so the loudest point sits at a comfortable level, and fades the tail.
        func finished(peak: Float = 0.8) -> [Float] {
            let m = buf.map(abs).max() ?? 1
            let k = m > 0 ? peak / m : 1
            let fade = min(buf.count, rate / 50)
            return buf.enumerated().map { i, s in
                s * k * (i >= buf.count - fade ? Float(buf.count - i) / Float(fade) : 1)
            }
        }
    }

    static func osc(_ w: Wave, _ phase: Double) -> Float {
        let x = phase - floor(phase)
        switch w {
        case .sine: return Float(sin(2 * .pi * x))
        case .square: return x < 0.5 ? 0.6 : -0.6
        case .saw: return Float(2 * x - 1)
        case .triangle: return Float(x < 0.5 ? 4 * x - 1 : 3 - 4 * x)
        }
    }

    /// Note frequency from a name like "C5" or "F#4".
    static func n(_ name: String) -> Double {
        let names = ["C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11]
        let octave = Int(String(name.last!))!
        let semis = names[String(name.dropLast())]!
        return 440 * pow(2, Double(semis + 12 * (octave + 1) - 69) / 12)
    }

    static func render(_ theme: SoundTheme, _ event: SoundEvent) -> [Float] {
        switch (theme, event) {
        case (.off, _): return []

        // Soft: sine chimes with a little room.
        case (.soft, .connect):
            var t = Track(0.9)
            t.tone(n("C6"), at: 0, dur: 0.35, vol: 0.35, release: 0.3)
            t.tone(n("G6"), at: 0.13, dur: 0.6, vol: 0.35, release: 0.5)
            t.echo(delay: 0.12, feedback: 0.25)
            return t.finished(peak: 0.6)
        case (.soft, .disconnect):
            var t = Track(0.8)
            t.tone(n("G5"), at: 0, dur: 0.3, vol: 0.35, release: 0.25)
            t.tone(n("C5"), at: 0.13, dur: 0.5, vol: 0.35, release: 0.45)
            return t.finished(peak: 0.55)
        case (.soft, .charged):
            var t = Track(1.1)
            for (i, note) in ["C6", "E6", "G6", "C7"].enumerated() {
                t.tone(n(note), at: Double(i) * 0.09, dur: 0.6, vol: 0.3, release: 0.5)
            }
            t.echo(delay: 0.14, feedback: 0.25)
            return t.finished(peak: 0.6)
        case (.soft, .low):
            var t = Track(0.9)
            t.tone(n("E5"), at: 0, dur: 0.35, vol: 0.4, release: 0.3)
            t.tone(n("E5"), at: 0.4, dur: 0.45, vol: 0.3, release: 0.4)
            return t.finished(peak: 0.55)

        // Hero: brass-style fanfares (two detuned, filtered saws with vibrato) over a drum thump.
        case (.hero, .connect):
            var t = Track(1.5)
            func brass(_ note: String, _ at: Double, _ dur: Double, _ vol: Float = 0.3) {
                t.tone(n(note), at: at, dur: dur, wave: .saw, vol: vol, attack: 0.03, release: 0.15,
                       vibrato: 5.5, cutoff: 2200, detune: 0.004)
            }
            t.noise(at: 0, dur: 0.35, vol: 0.9, brown: true, cutoff: 180, release: 0.3)
            brass("G4", 0.0, 0.16); brass("C5", 0.16, 0.16); brass("E5", 0.32, 0.16)
            brass("G5", 0.48, 0.9, 0.34); brass("E5", 0.48, 0.9, 0.2); brass("C5", 0.48, 0.9, 0.2)
            t.noise(at: 0.48, dur: 0.6, vol: 0.8, brown: true, cutoff: 150, release: 0.5)
            t.echo(delay: 0.18, feedback: 0.2)
            return t.finished()
        case (.hero, .disconnect):
            var t = Track(1.2)
            for (i, note) in ["G5", "E5", "C5"].enumerated() {
                t.tone(n(note), at: Double(i) * 0.18, dur: i == 2 ? 0.7 : 0.2, wave: .saw, vol: 0.28,
                       attack: 0.03, release: 0.15, vibrato: 5, cutoff: 1500, detune: 0.004)
            }
            return t.finished(peak: 0.7)
        case (.hero, .charged):
            var t = Track(1.6)
            for note in ["C4", "G4", "C5", "E5", "G5"] {
                t.tone(n(note), at: 0, dur: 1.4, wave: .saw, vol: 0.18, attack: 0.25, release: 0.5,
                       vibrato: 5, cutoff: 2600, detune: 0.005)
            }
            t.noise(at: 0, dur: 1.0, vol: 0.5, brown: true, cutoff: 160, attack: 0.2, release: 0.6)
            return t.finished()
        case (.hero, .low):
            var t = Track(1.2)
            for k in 0..<2 {
                let at = Double(k) * 0.5
                t.tone(n("E3"), at: at, dur: 0.22, wave: .saw, vol: 0.35, attack: 0.02, release: 0.1, cutoff: 900, detune: 0.005)
                t.tone(n("F3"), at: at + 0.22, dur: 0.25, wave: .saw, vol: 0.35, attack: 0.02, release: 0.15, cutoff: 900, detune: 0.005)
            }
            return t.finished(peak: 0.7)

        // Thunder: brown-noise rumbles, white-noise cracks, high sparkles.
        case (.thunder, .connect):
            var t = Track(1.8)
            t.noise(at: 0, dur: 0.6, vol: 0.9, brown: true, cutoff: 120, cutoffTo: 400, attack: 0.15, release: 0.2)
            t.noise(at: 0.45, dur: 0.25, vol: 0.9, cutoff: 9000, cutoffTo: 2000, attack: 0.002, release: 0.2)
            t.noise(at: 0.5, dur: 1.2, vol: 0.8, brown: true, cutoff: 250, cutoffTo: 80, attack: 0.02, release: 1.0)
            for (i, f) in [2637.0, 3136, 3951, 4699].enumerated() {
                t.tone(f, at: 0.55 + Double(i) * 0.07, dur: 0.6, vol: 0.08, release: 0.5)
            }
            return t.finished()
        case (.thunder, .disconnect):
            var t = Track(1.3)
            t.noise(at: 0, dur: 1.2, vol: 0.9, brown: true, cutoff: 300, cutoffTo: 60, attack: 0.05, release: 1.0)
            return t.finished(peak: 0.7)
        case (.thunder, .charged):
            var t = Track(1.6)
            t.noise(at: 0, dur: 0.2, vol: 0.9, cutoff: 9000, cutoffTo: 2500, attack: 0.002, release: 0.15)
            t.noise(at: 0.05, dur: 0.8, vol: 0.6, brown: true, cutoff: 200, cutoffTo: 70, release: 0.6)
            for (i, note) in ["C6", "E6", "G6", "C7", "E7"].enumerated() {
                t.tone(n(note), at: 0.25 + Double(i) * 0.08, dur: 0.8, vol: 0.12, release: 0.7)
            }
            t.echo(delay: 0.15, feedback: 0.3)
            return t.finished()
        case (.thunder, .low):
            var t = Track(1.8)
            t.noise(at: 0, dur: 1.7, vol: 0.9, brown: true, cutoff: 90, cutoffTo: 160, attack: 0.5, release: 1.0)
            return t.finished(peak: 0.65)

        // Cosmic: swept noise whooshes, gliding sines with a hum, sonar pings with echo.
        case (.cosmic, .connect):
            var t = Track(1.4)
            t.noise(at: 0, dur: 0.7, vol: 0.5, cutoff: 300, cutoffTo: 6000, attack: 0.3, release: 0.3)
            t.tone(180, to: 720, at: 0.1, dur: 0.6, wave: .triangle, vol: 0.3, attack: 0.1, release: 0.1)
            t.tone(n("A5"), at: 0.65, dur: 0.7, vol: 0.25, release: 0.6, vibrato: 7)
            t.tone(n("E6"), at: 0.65, dur: 0.7, vol: 0.15, release: 0.6, vibrato: 7)
            t.echo(delay: 0.2, feedback: 0.3)
            return t.finished()
        case (.cosmic, .disconnect):
            var t = Track(1.1)
            t.tone(800, to: 140, at: 0, dur: 0.7, wave: .triangle, vol: 0.35, attack: 0.02, release: 0.3)
            t.noise(at: 0, dur: 0.7, vol: 0.3, cutoff: 5000, cutoffTo: 200, release: 0.4)
            t.echo(delay: 0.18, feedback: 0.25)
            return t.finished(peak: 0.7)
        case (.cosmic, .charged):
            var t = Track(1.6)
            for (i, note) in ["E6", "B6", "G#6", "E7", "B7"].enumerated() {
                t.tone(n(note), at: Double(i) * 0.07, dur: 0.4, vol: 0.2, release: 0.35)
            }
            t.echo(delay: 0.16, feedback: 0.45, repeats: 4)
            return t.finished()
        case (.cosmic, .low):
            var t = Track(1.8)
            t.tone(1250, at: 0, dur: 0.5, vol: 0.4, attack: 0.003, release: 0.48)
            t.echo(delay: 0.35, feedback: 0.4, repeats: 3)
            return t.finished(peak: 0.65)

        // Arcade: square-wave arpeggios and glides.
        case (.arcade, .connect):
            var t = Track(0.7)
            for (i, note) in ["C5", "E5", "G5", "C6", "E6", "G6"].enumerated() {
                t.tone(n(note), at: Double(i) * 0.055, dur: 0.06, wave: .square, vol: 0.25, attack: 0.002, release: 0.01)
            }
            t.tone(n("C7"), at: 0.33, dur: 0.25, wave: .square, vol: 0.22, attack: 0.002, release: 0.15)
            return t.finished(peak: 0.55)
        case (.arcade, .disconnect):
            var t = Track(0.6)
            for (i, note) in ["G5", "E5", "C5", "G4"].enumerated() {
                t.tone(n(note), at: Double(i) * 0.08, dur: 0.09, wave: .square, vol: 0.25, attack: 0.002, release: 0.02)
            }
            return t.finished(peak: 0.5)
        case (.arcade, .charged):
            var t = Track(0.7)
            t.tone(n("B5"), at: 0, dur: 0.08, wave: .square, vol: 0.25, attack: 0.002, release: 0.01)
            t.tone(n("E6"), at: 0.08, dur: 0.5, wave: .square, vol: 0.25, attack: 0.002, release: 0.4)
            return t.finished(peak: 0.55)
        case (.arcade, .low):
            var t = Track(1.0)
            // An original "power draining" blip: two short pairs, then a falling glide.
            for (i, note) in ["A5", "A4", "G5", "G4"].enumerated() {
                t.tone(n(note), at: Double(i) * 0.09, dur: 0.08, wave: .square, vol: 0.22, attack: 0.002, release: 0.02)
            }
            t.tone(n("D5"), to: 110, at: 0.42, dur: 0.45, wave: .square, vol: 0.2, attack: 0.002, release: 0.15)
            return t.finished(peak: 0.5)
        }
    }
}
