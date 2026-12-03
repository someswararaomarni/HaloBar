import AppKit
import SwiftUI

/// Which colour palette the UI uses.
enum PaletteChoice: String, CaseIterable, Identifiable {
    /// Samsung blue for Galaxy buds, Realme yellow for Realme / OnePlus / OPPO buds.
    case brand
    /// The accent colour chosen in System Settings.
    case system
    var id: String { rawValue }
    var title: String { self == .brand ? "Brand match" : "System accent" }
}

/// Background material of the menu bar panel.
enum GlassStyle: String, CaseIterable, Identifiable {
    case frosted, liquid, solid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .frosted: "Frosted"
        case .liquid: "Liquid Glass"
        case .solid: "Solid"
        }
    }
    /// Liquid Glass needs macOS 26; older systems fall back to Frosted.
    static var liquidAvailable: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }
    var effective: GlassStyle { self == .liquid && !Self.liquidAvailable ? .frosted : self }
}

enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// A colour that resolves differently in Light and Dark mode.
func dynamicColor(light: NSColor, dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    })
}

private func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Every colour the popover uses, tuned per palette for Light and Dark mode.
struct BudsTheme {
    /// Selected controls, switches, prominent buttons.
    var accent: Color
    /// Text and icons drawn on top of `accent`.
    var onAccent: Color
    /// Neutral layer of each section card.
    var cardBase: Color
    /// Faint brand tint laid over `cardBase`.
    var cardTint: Color
    /// Unselected circle / chip fill.
    var control: Color
    /// Nothing-style look: dot-grid cards and dot-matrix section titles with a red dot.
    var dotted = false

    static func make(brand: ThemeBrand?, palette: PaletteChoice, glass: GlassStyle, custom: UInt32? = nil) -> BudsTheme {
        // Liquid Glass shows more of what's behind it, so cards get lighter; Solid gets slightly firmer cards.
        let baseAlpha: (CGFloat, CGFloat) = switch glass.effective {
        case .liquid: (0.035, 0.06)
        case .frosted: (0.05, 0.075)
        case .solid: (0.06, 0.09)
        }
        let cardBase = dynamicColor(light: NSColor(white: 0, alpha: baseAlpha.0), dark: NSColor(white: 1, alpha: baseAlpha.1))
        let control = dynamicColor(light: NSColor(white: 0, alpha: 0.08), dark: NSColor(white: 1, alpha: 0.12))

        if palette == .brand, let custom {
            let c = AccentColors.from(custom)
            return BudsTheme(
                accent: dynamicColor(light: rgb(c.light), dark: rgb(c.dark)),
                onAccent: dynamicColor(light: rgb(c.onLight), dark: rgb(c.onDark)),
                cardBase: cardBase,
                cardTint: dynamicColor(light: rgb(c.light, 0.05), dark: rgb(c.dark, 0.07)),
                control: dynamicColor(light: rgb(c.light, 0.10), dark: rgb(c.dark, 0.16)))
        }
        guard palette == .brand, let brand else {
            return BudsTheme(accent: .accentColor, onAccent: .white, cardBase: cardBase, cardTint: .clear, control: control)
        }
        let c = AccentOverride.current ?? brand.colors
        if brand == .nothing, AccentOverride.current == nil {
            // Monochrome: black controls on light, white on dark, neutral cards with a dot grid.
            return BudsTheme(
                accent: dynamicColor(light: rgb(0x111111), dark: rgb(0xF2F2F2)),
                onAccent: dynamicColor(light: rgb(0xFFFFFF), dark: rgb(0x111111)),
                cardBase: cardBase, cardTint: .clear,
                control: dynamicColor(light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.11)),
                dotted: true)
        }
        return BudsTheme(
            accent: dynamicColor(light: rgb(c.light), dark: rgb(c.dark)),
            onAccent: dynamicColor(light: rgb(c.onLight), dark: rgb(c.onDark)),
            cardBase: cardBase,
            cardTint: dynamicColor(light: rgb(c.light, 0.05), dark: rgb(c.dark, 0.07)),
            control: dynamicColor(light: rgb(c.light, 0.10), dark: rgb(c.dark, 0.16)))
    }
}

/// Accent colours for one mode pair: a deeper tone for Light, a lifted one for Dark, and the text colour on each.
struct AccentColors {
    let light: UInt32, dark: UInt32, onLight: UInt32, onDark: UInt32

    /// A full pair from one picked colour: the colour itself for Light, a lifted tone for Dark,
    /// and white or near-black text depending on which reads better.
    static func from(_ hex: UInt32) -> AccentColors {
        let r = Double(hex >> 16 & 0xFF), g = Double(hex >> 8 & 0xFF), b = Double(hex & 0xFF)
        func lift(_ v: Double) -> UInt32 { UInt32(min(255, v + (255 - v) * 0.3)) }
        let dark = lift(r) << 16 | lift(g) << 8 | lift(b)
        func on(_ h: UInt32) -> UInt32 {
            let l = 0.299 * Double(h >> 16 & 0xFF) + 0.587 * Double(h >> 8 & 0xFF) + 0.114 * Double(h & 0xFF)
            return l > 160 ? 0x111111 : 0xFFFFFF
        }
        _ = (r, g, b)
        return AccentColors(light: hex, dark: dark, onLight: on(hex), onDark: on(dark))
    }

    /// Custom colour saved for one pair of buds, if any.
    static func custom(for address: String?) -> UInt32? {
        guard let address, let s = UserDefaults.standard.string(forKey: "accent.\(address)") else { return nil }
        return UInt32(s, radix: 16)
    }
}

/// Which brand's colours the popover wears.
enum ThemeBrand {
    case samsung, oneplus, realme, noise, sony, soundcore, nothing, huawei, pixel, xiaomi, jbl

    static func of(family: BudsFamily?, name: String?) -> ThemeBrand? {
        guard let family else { return nil }
        switch family {
        case .samsung: return .samsung
        case .oppo: return (name ?? "").lowercased().contains("oneplus") ? .oneplus : .realme
        case .noise: return .noise
        case .sony: return .sony
        case .soundcore: return .soundcore
        case .nothing: return .nothing
        case .huawei: return .huawei
        case .pixel: return .pixel
        case .xiaomi: return .xiaomi
        case .jbl: return .jbl
        }
    }

    var colors: AccentColors {
        switch self {
        case .samsung: AccentColors(light: 0x7B3FF2, dark: 0xA57BFF, onLight: 0xFFFFFF, onDark: 0xFFFFFF)   // Galaxy violet
        case .oneplus: AccentColors(light: 0xE5303F, dark: 0xFF5F6A, onLight: 0xFFFFFF, onDark: 0xFFFFFF)   // Crimson
        case .noise: AccentColors(light: 0x2563EB, dark: 0x60A5FA, onLight: 0xFFFFFF, onDark: 0x0B1E3F)  // Electric blue
        case .sony: AccentColors(light: 0x3F3F46, dark: 0xD4D4D8, onLight: 0xFFFFFF, onDark: 0x18181B)       // Graphite
        case .soundcore: AccentColors(light: 0x0284C7, dark: 0x38BDF8, onLight: 0xFFFFFF, onDark: 0x082F49)  // Sky blue
        case .nothing: AccentColors(light: 0x111111, dark: 0xF2F2F2, onLight: 0xFFFFFF, onDark: 0x111111)    // Monochrome, dotted
        case .huawei: AccentColors(light: 0xC2410C, dark: 0xFB923C, onLight: 0xFFFFFF, onDark: 0x2A0E02)     // Copper
        case .pixel: AccentColors(light: 0xD9485F, dark: 0xFF8597, onLight: 0xFFFFFF, onDark: 0x3A0A12)      // Coral
        case .xiaomi: AccentColors(light: 0xC026D3, dark: 0xE879F9, onLight: 0xFFFFFF, onDark: 0x3B0742)     // Magenta
        case .jbl: AccentColors(light: 0x4D8C00, dark: 0xA6E22E, onLight: 0xFFFFFF, onDark: 0x1A2E00)        // Lime (placeholder)
        case .realme: AccentColors(light: 0x0E9C9C, dark: 0x3DD6C6, onLight: 0xFFFFFF, onDark: 0x06302C)    // Teal
        }
    }
}

private struct BudsThemeKey: EnvironmentKey {
    static let defaultValue = BudsTheme.make(brand: nil, palette: .system, glass: .frosted)
}

extension EnvironmentValues {
    var budsTheme: BudsTheme {
        get { self[BudsThemeKey.self] }
        set { self[BudsThemeKey.self] = newValue }
    }
}

/// Section card background: neutral layer plus the brand tint.
struct CardBackground: View {
    @Environment(\.budsTheme) private var theme
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.cardBase)
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.cardTint)
            if theme.dotted { DotGrid().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
        }
    }
}

/// Preview-only: `--accent LIGHT,DARK,ON_LIGHT,ON_DARK` (hex) overrides the brand colours
/// so candidate palettes can be rendered in the real UI.
enum AccentOverride {
    static let current: AccentColors? = {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--accent"), a.count > i + 1 else { return nil }
        let v = a[i + 1].split(separator: ",").compactMap { UInt32($0, radix: 16) }
        guard v.count == 4 else { return nil }
        return AccentColors(light: v[0], dark: v[1], onLight: v[2], onDark: v[3])
    }()
}

/// Faint dot-matrix texture (drawn, not an image) for the Nothing-style theme.
struct DotGrid: View {
    var spacing: CGFloat = 7
    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            var y = spacing / 2
            while y < size.height {
                var x = spacing / 2
                while x < size.width {
                    path.addEllipse(in: CGRect(x: x - 0.6, y: y - 0.6, width: 1.2, height: 1.2))
                    x += spacing
                }
                y += spacing
            }
            ctx.fill(path, with: .color(.primary.opacity(0.09)))
        }
        .allowsHitTesting(false)
    }
}

/// Signature red dot used beside section titles in the Nothing-style theme.
let nothingRed = Color(red: 0.84, green: 0.10, blue: 0.13)
