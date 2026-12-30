import AppKit
import SwiftUI

/// User-selectable appearance (Settings → Appearance), persisted in UserDefaults.
enum AppTheme: String, CaseIterable, Identifiable {
    case dark = "Dark"
    case light = "Light"
    case system = "System"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        case .system: return "circle.lefthalf.fill"
        }
    }

    /// SwiftUI scheme to force; nil = follow macOS.
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    /// AppKit appearance for the hosting panel (keeps dynamic NSColors in sync).
    var nsAppearance: NSAppearance? {
        switch self {
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        case .system: return nil
        }
    }
}

/// Visual language modelled on the reference: pure-black flush panel,
/// charcoal cards, hairline borders, tiny tracked-out caps labels.
/// Every token is a dynamic colour: the dark values are the original
/// palette, the light values are the matching light palette. They flip
/// when the root view applies `preferredColorScheme` (see RootView) or
/// when the panel's NSAppearance changes.
enum DS {
    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(red: r, green: g, blue: b, alpha: a)
    }

    /// Dynamic colour resolved from the current appearance (darkAqua vs aqua).
    private static func dyn(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    // Panel & cards
    static let panelTop = dyn(dark: rgb(0.030, 0.030, 0.036), light: rgb(1, 1, 1))
    static let panel = dyn(dark: rgb(0.020, 0.020, 0.024),      // ~#050506
                           light: rgb(0.949, 0.949, 0.961))    // ~#F2F2F5
    static let card = dyn(dark: rgb(1, 1, 1, 0.055), light: rgb(1, 1, 1))
    static let cardStrong = dyn(dark: rgb(1, 1, 1, 0.085), light: rgb(0, 0, 0, 0.06))
    static let cardBorder = dyn(dark: rgb(1, 1, 1, 0.075), light: rgb(0, 0, 0, 0.09))
    static let toolbarBg = dyn(dark: rgb(1, 1, 1, 0.055), light: rgb(1, 1, 1))
    static let inputBg = dyn(dark: rgb(1, 1, 1, 0.07), light: rgb(0, 0, 0, 0.055))
    static let fillSubtle = dyn(dark: rgb(1, 1, 1, 0.08), light: rgb(0, 0, 0, 0.06))
    static let fillStrong = dyn(dark: rgb(1, 1, 1, 0.12), light: rgb(0, 0, 0, 0.10))
    static let track = dyn(dark: rgb(1, 1, 1, 0.10), light: rgb(0, 0, 0, 0.08))
    static let divider = dyn(dark: rgb(1, 1, 1, 0.07), light: rgb(0, 0, 0, 0.08))
    static let shadowColor = dyn(dark: rgb(0, 0, 0, 0.55), light: rgb(0, 0, 0, 0.22))

    // Inverted accents (selected pills, header badge, toolbar selection)
    static let accentFill = dyn(dark: rgb(1, 1, 1), light: rgb(0.078, 0.078, 0.090))
    static let onAccent = dyn(dark: rgb(0, 0, 0), light: rgb(1, 1, 1))

    // Text
    static let textPrimary = dyn(dark: rgb(1, 1, 1), light: rgb(0.078, 0.078, 0.090))
    static let textSecondary = dyn(dark: rgb(1, 1, 1, 0.48), light: rgb(0, 0, 0, 0.58))
    static let textTertiary = dyn(dark: rgb(1, 1, 1, 0.30), light: rgb(0, 0, 0, 0.40))

    // Market colours (slightly deepened in light mode for contrast on white)
    static let green = dyn(dark: rgb(0.110, 0.780, 0.460),      // ~#1CC775
                           light: rgb(0.040, 0.620, 0.340))
    static let red = dyn(dark: rgb(0.918, 0.224, 0.263),        // ~#EA3943
                         light: rgb(0.880, 0.160, 0.200))
    static let yellow = dyn(dark: rgb(0.960, 0.770, 0.200),
                            light: rgb(0.820, 0.580, 0.040))
    static let orange = dyn(dark: rgb(0.973, 0.576, 0.102),     // BTC
                            light: rgb(0.900, 0.500, 0.060))
    static let blue = dyn(dark: rgb(0.320, 0.560, 0.980),
                          light: rgb(0.160, 0.420, 0.920))

    static func changeColor(_ v: Double?) -> Color {
        guard let v else { return textSecondary }
        if v > 0.05 { return green }
        if v < -0.05 { return red }
        return textSecondary
    }

    // Radii
    static let panelRadius: CGFloat = 26
    static let cardRadius: CGFloat = 16
    static let pillRadius: CGFloat = 12

    // Type helpers
    static func cardLabel(_ text: String, icon: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 8, weight: .bold)) }
            Text(text.uppercased())
                .font(.system(size: 8.5, weight: .semibold))
                .tracking(1.15)
        }
        .foregroundStyle(textSecondary)
    }

    static func bigValue(_ text: String, size: CGFloat = 21) -> some View {
        Text(text)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    static func subLabel(_ text: String, color: Color = DS.textSecondary, size: CGFloat = 9.5) -> some View {
        Text(text)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

extension View {
    /// Charcoal widget card straight from the reference.
    func widgetCard() -> some View {
        self
            .padding(13)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous)
                    .strokeBorder(DS.cardBorder, lineWidth: 0.75)
            )
    }

    func panelShadow() -> some View {
        shadow(color: DS.shadowColor, radius: 22, x: 0, y: 12)
    }
}

// MARK: - Formatting

enum Fmt {
    static func price(_ v: Double, currency: CryptoCurrency) -> String {
        let s = currency.symbol
        let a = abs(v)
        if a >= 1000 { return "\(s)\(grouped(v, decimals: 0))" }
        if a >= 1 { return "\(s)\(grouped(v, decimals: 2))" }
        if a >= 0.01 { return "\(s)\(grouped(v, decimals: 3))" }
        return "\(s)\(String(format: "%.5f", v))"
    }

    static func compactPrice(_ v: Double, currency: CryptoCurrency) -> String {
        let s = currency.symbol
        let a = abs(v)
        if a >= 1000 { return "\(s)\(grouped(v, decimals: 0))" }
        if a >= 10 { return "\(s)\(grouped(v, decimals: 2))" }
        if a >= 1 { return "\(s)\(grouped(v, decimals: 2))" }
        if a >= 0.01 { return "\(s)\(String(format: "%.3f", v))" }
        return "\(s)\(String(format: "%.5f", v))"
    }

    static func compactMoney(_ v: Double, currency: CryptoCurrency) -> String {
        let s = currency.symbol
        let a = abs(v)
        if a >= 1e12 { return String(format: "%@%.2fT", s, v / 1e12) }
        if a >= 1e9 { return String(format: "%@%.1fB", s, v / 1e9) }
        if a >= 1e6 { return String(format: "%@%.1fM", s, v / 1e6) }
        if a >= 1e3 { return String(format: "%@%.1fK", s, v / 1e3) }
        return String(format: "%@%.0f", s, v)
    }

    static func percent(_ v: Double?, decimals: Int = 1, signed: Bool = true) -> String {
        guard let v else { return "—" }
        if abs(v) < 0.05 && decimals == 1 { return "0.0%" }
        let sign = signed && v > 0 ? "+" : ""
        return String(format: "%@%.\(decimals)f%%", sign, v)
    }

    static func grouped(_ v: Double, decimals: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = decimals
        f.minimumFractionDigits = decimals
        f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }

    static func relativeTime(_ date: Date, relativeTo now: Date = Date()) -> String {
        let s = max(0, Int(now.timeIntervalSince(date)))
        if s < 5 { return "just now" }
        if s < 60 { return "\(s)s ago" }
        let m = s / 60
        if m < 60 { return "\(m)m ago" }
        return "\(s / 3600)h ago"
    }

    static func supply(_ v: Double?) -> String {
        guard let v else { return "—" }
        if v >= 1e9 { return String(format: "%.1fB", v / 1e9) }
        if v >= 1e6 { return String(format: "%.1fM", v / 1e6) }
        return grouped(v, decimals: 0)
    }
}
