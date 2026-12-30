import SwiftUI

/// Visual language modelled on the reference: pure-black flush panel,
/// charcoal cards, hairline borders, tiny tracked-out caps labels.
enum DS {
    // Panel & cards
    static let panel = Color(red: 0.020, green: 0.020, blue: 0.024)      // ~#050506
    static let card = Color.white.opacity(0.055)
    static let cardStrong = Color.white.opacity(0.085)
    static let cardBorder = Color.white.opacity(0.075)
    static let toolbarBg = Color.white.opacity(0.055)

    // Text
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.48)
    static let textTertiary = Color.white.opacity(0.30)

    // Market colours
    static let green = Color(red: 0.110, green: 0.780, blue: 0.460)      // ~#1CC775
    static let red = Color(red: 0.918, green: 0.224, blue: 0.263)        // ~#EA3943
    static let yellow = Color(red: 0.960, green: 0.770, blue: 0.200)
    static let orange = Color(red: 0.973, green: 0.576, blue: 0.102)     // BTC
    static let blue = Color(red: 0.320, green: 0.560, blue: 0.980)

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
        shadow(color: .black.opacity(0.55), radius: 22, x: 0, y: 12)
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
        return "\(s)\(String(format: "%.4f", v))"
    }

    static func compactPrice(_ v: Double, currency: CryptoCurrency) -> String {
        let s = currency.symbol
        let a = abs(v)
        if a >= 1000 { return "\(s)\(grouped(v, decimals: 0))" }
        if a >= 10 { return "\(s)\(grouped(v, decimals: 2))" }
        if a >= 1 { return "\(s)\(grouped(v, decimals: 2))" }
        return "\(s)\(String(format: "%.3f", v))"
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
