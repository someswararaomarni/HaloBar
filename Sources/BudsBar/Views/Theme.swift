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

    static func make(family: BudsFamily?, palette: PaletteChoice, glass: GlassStyle) -> BudsTheme {
        // Liquid Glass shows more of what's behind it, so cards get lighter; Solid gets slightly firmer cards.
        let baseAlpha: (CGFloat, CGFloat) = switch glass.effective {
        case .liquid: (0.035, 0.06)
        case .frosted: (0.05, 0.075)
        case .solid: (0.06, 0.09)
        }
        let cardBase = dynamicColor(light: NSColor(white: 0, alpha: baseAlpha.0), dark: NSColor(white: 1, alpha: baseAlpha.1))
        let control = dynamicColor(light: NSColor(white: 0, alpha: 0.08), dark: NSColor(white: 1, alpha: 0.12))

        guard palette == .brand, let family else {
            return BudsTheme(accent: .accentColor, onAccent: .white, cardBase: cardBase, cardTint: .clear, control: control)
        }
        switch family {
        case .samsung:
            // Galaxy blue: deeper in light mode for contrast, lifted in dark so it doesn't sink into the background.
            return BudsTheme(
                accent: dynamicColor(light: rgb(0x2F6BFF), dark: rgb(0x5C8DFF)),
                onAccent: .white,
                cardBase: cardBase,
                cardTint: dynamicColor(light: rgb(0x2F6BFF, 0.05), dark: rgb(0x5C8DFF, 0.07)),
                control: dynamicColor(light: rgb(0x2F6BFF, 0.10), dark: rgb(0x5C8DFF, 0.16)))
        case .oppo:
            // realme yellow: a richer gold in light mode so it reads on white; dark text on top in both modes.
            return BudsTheme(
                accent: dynamicColor(light: rgb(0xEDB900), dark: rgb(0xFFD43B)),
                onAccent: dynamicColor(light: rgb(0x2E2400), dark: rgb(0x2E2400)),
                cardBase: cardBase,
                cardTint: dynamicColor(light: rgb(0xC99A00, 0.06), dark: rgb(0xFFD43B, 0.06)),
                control: dynamicColor(light: rgb(0xC99A00, 0.12), dark: rgb(0xFFD43B, 0.14)))
        }
    }
}

private struct BudsThemeKey: EnvironmentKey {
    static let defaultValue = BudsTheme.make(family: nil, palette: .system, glass: .frosted)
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
        }
    }
}
