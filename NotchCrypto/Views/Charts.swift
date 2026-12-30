import SwiftUI

// MARK: - Smooth path helpers

enum PathHelp {
    static func smoothPath(points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        for i in 1..<points.count {
            let prev = points[max(0, i - 2)]
            let cur = points[i - 1]
            let next = points[i]
            let after = points[min(points.count - 1, i + 1)]
            let c1 = CGPoint(x: (cur.x + prev.x) / 2 + (next.x - prev.x) / 4 * 0.5 + (next.x - cur.x) * 0.18,
                             y: (cur.y + prev.y) / 2 + (next.y - prev.y) / 4 * 0.5 + (next.y - cur.y) * 0.18)
            let c2 = CGPoint(x: next.x - (after.x - cur.x) * 0.18,
                             y: next.y - (after.y - cur.y) * 0.18)
            // Simpler stable Catmull-Rom -> cubic:
            let p0 = points[max(0, i - 2)]
            let p1 = points[i - 1]
            let p2 = points[i]
            let p3 = points[min(points.count - 1, i + 1)]
            let cp1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let cp2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            _ = (c1, c2)
            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
        return path
    }

    static func points(values: [Double], in rect: CGRect, padY: CGFloat = 3) -> [CGPoint] {
        guard !values.isEmpty else { return [] }
        let minV = values.min() ?? 0
        let maxV = values.max() ?? 1
        let span = max(maxV - minV, maxV * 0.001, 0.0001)
        let h = rect.height - padY * 2
        return values.enumerated().map { i, v in
            let x = values.count == 1 ? rect.midX : rect.minX + CGFloat(i) / CGFloat(values.count - 1) * rect.width
            let y = rect.minY + padY + h * (1 - CGFloat((v - minV) / span))
            return CGPoint(x: x, y: y)
        }
    }
}

// MARK: - Sparkline (line + soft area + end dot)

struct SparklineView: View {
    var values: [Double]
    var color: Color
    var lineWidth: CGFloat = 1.6
    var showArea: Bool = true
    var showEndDot: Bool = true

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if showArea && values.count > 1 {
                    SparklineShape(values: values, area: true)
                        .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.0)],
                                             startPoint: .top, endPoint: .bottom))
                }
                SparklineShape(values: values, area: false)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                if showEndDot && values.count > 1 {
                    let pts = PathHelp.points(values: values, in: geo.frame(in: .local))
                    if let p = pts.last {
                        Circle().fill(color.opacity(0.25)).frame(width: 10, height: 10).position(p)
                        Circle().fill(color).frame(width: 4.5, height: 4.5).position(p)
                    }
                }
            }
        }
    }
}

private struct SparklineShape: Shape {
    var values: [Double]
    var area: Bool
    func path(in rect: CGRect) -> Path {
        let pts = PathHelp.points(values: values, in: rect)
        let line = PathHelp.smoothPath(points: pts)
        guard area, let first = pts.first, let last = pts.last else { return line }
        var p = line
        p.addLine(to: CGPoint(x: last.x, y: rect.maxY))
        p.addLine(to: CGPoint(x: first.x, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Area chart with grid + min/max

struct AreaChartView: View {
    var values: [Double]
    var color: Color
    var currency: CryptoCurrency

    var body: some View {
        GeometryReader { geo in
            let rect = geo.frame(in: .local)
            let pts = PathHelp.points(values: values, in: rect.insetBy(dx: 2, dy: 6))
            ZStack {
                // gridlines
                ForEach(0..<4, id: \.self) { i in
                    let y = rect.minY + rect.height * CGFloat(i) / 3
                    Path { p in
                        p.move(to: CGPoint(x: rect.minX, y: y))
                        p.addLine(to: CGPoint(x: rect.maxX, y: y))
                    }
                    .stroke(Color.white.opacity(0.055), lineWidth: 1)
                }
                if values.count > 1 {
                    // fill
                    SparklineShape(values: values, area: true)
                        .fill(LinearGradient(colors: [color.opacity(0.22), color.opacity(0.015)],
                                             startPoint: .top, endPoint: .bottom))
                    SparklineShape(values: values, area: false)
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    if let p = pts.last {
                        Circle().fill(color.opacity(0.22)).frame(width: 14, height: 14).position(p)
                        Circle().fill(.white).frame(width:  caveDot, height: caveDot).position(p)
                        Circle().stroke(color, lineWidth: 2).frame(width: 7, height: 7).position(p)
                    }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if let hi = values.max() {
                Text(Fmt.compactPrice(hi, currency: currency))
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                    .padding(.top, 2)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let lo = values.min() {
                Text(Fmt.compactPrice(lo, currency: currency))
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
        }
    }
    private var caveDot: CGFloat { 7 }
}

// MARK: - Mini bars (reference: SCREEN TIME / CLAUDE cards)

struct BarSparkView: View {
    var values: [Double]
    var color: Color = .white
    var highlightLast: Bool = true

    var body: some View {
        GeometryReader { geo in
            // Normalise min->max so the bars read as a streak/equaliser (like the reference)
            let minV = values.min() ?? 0
            let span = max((values.max() ?? 1) - minV, 0.0001)
            HStack(alignment: .bottom, spacing: max(1.5, geo.size.width / CGFloat(max(values.count, 1)) * 0.28)) {
                ForEach(values.enumerated().map { $0 }, id: \.offset) { i, v in
                    let frac = CGFloat(max((v - minV) / span, 0))
                    let isLast = i == values.count - 1
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(isLast && highlightLast ? Color.white : color.opacity(isLast ? 0.95 : 0.38))
                        .frame(height: max(2, geo.size.height * (0.20 + 0.80 * frac)))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: geo.size.height, alignment: .bottom)
        }
    }
}

// MARK: - Ring gauge (reference: SYSTEM rings 17 / 56 / 90)

struct RingView: View {
    var value: Double          // 0...100
    var label: String
    var centerText: String? = nil
    var color: Color = .white
    var size: CGFloat = 52

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: 3.5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(value / 100, 0), 1)))
                    .stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(centerText ?? "\(Int(value.rounded()))")
                    .font(.system(size: size * 0.30, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            Text(label.uppercased())
                .font(.system(size: 7.5, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(DS.textTertiary)
        }
    }
}

// MARK: - Fear & Greed semicircle gauge

struct GaugeView: View {
    var value: Int // 0...100
    var size: CGFloat = 118

    private var fraction: CGFloat { CGFloat(min(max(value, 0), 100)) / 100 }

    var body: some View {
        ZStack {
            // track
            ArcShape().stroke(Color.white.opacity(0.09), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            // gradient value arc (drawn in segments is overkill; use red->yellow->green via trimmed arcs is complex,
            // single dynamic colour reads clearer at this size)
            ArcShape()
                .trim(from: 0, to: fraction)
                .stroke(fearColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
            // needle dot
            GeometryReader { geo in
                let r = min(geo.size.width, geo.size.height * 2) / 2 - 4
                let angle = Double.pi * (1 - fraction) // pi ... 0
                let cx = geo.size.width / 2 + CGFloat(cos(angle)) * r
                let cy = geo.size.height - 1 + CGFloat(sin(angle)) * -r + 4
                Circle().fill(.white).frame(width: 10, height: 10)
                    .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 1))
                    .position(x: cx, y: min(cy, geo.size.height - 2))
            }
            .frame(height: size / 2 + 6)
        }
        .frame(width: size, height: size / 2 + 8)
    }

    private var fearColor: Color {
        switch value {
        case 0...24: return DS.red
        case 25...46: return Color(red: 0.950, green: 0.550, blue: 0.280)
        case 47...54: return DS.yellow
        case 55...74: return Color(red: 0.400, green: 0.830, blue: 0.420)
        default: return DS.green
        }
    }
}

private struct ArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.maxY - 4)
        let radius = min(rect.width / 2 - 5, rect.height - 6)
        p.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        return p
    }
}

// MARK: - Coin avatar

struct CoinAvatar: View {
    var coin: Coin
    var size: CGFloat = 30

    private var glyph: String {
        switch coin.id {
        case "bitcoin": return "₿"
        case "ethereum": return "Ξ"
        case "tether": return "₮"
        case "binancecoin": return "◆"
        case "solana": return "◎"
        case "ripple": return "✕"
        case "usd-coin": return "$"
        case "cardano": return "●"
        case "dogecoin": return "Ð"
        default: return String(coin.upperSymbol.prefix(1))
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(coin.accent.opacity(0.18))
            Circle().strokeBorder(coin.accent.opacity(0.45), lineWidth: 0.75)
            if coin.id == "ethereum" {
                EthDiamond(color: coin.accent)
                    .frame(width: size * 0.58, height: size * 0.58)
            } else {
                Text(glyph)
                    .font(.system(size: size * 0.52, weight: .bold))
                    .foregroundStyle(coin.accent == Color(red: 0.450, green: 0.510, blue: 0.580) ? Color.white.opacity(0.85) : coin.accent)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Price text that flashes green/red whenever a realtime tick moves it.
/// The flash itself can be turned off in Settings; prices still update instantly.
struct FlashPriceText: View {
    @EnvironmentObject var state: NotchState
    var text: String
    var tickID: Int
    var up: Bool
    var fontSize: CGFloat = 12.5
    var weight: Font.Weight = .bold
    var baseColor: Color = .white

    @State private var flashColor: Color?

    var body: some View {
        Text(text)
            .font(.system(size: fontSize, weight: weight))
            .foregroundStyle(state.flashOnTick ? (flashColor ?? baseColor) : baseColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .onChange(of: tickID) { _ in
                guard tickID > 0, state.flashOnTick else { return }
                flashColor = up ? DS.green : DS.red
                withAnimation(.easeOut(duration: 0.55).delay(0.04)) {
                    flashColor = nil
                }
            }
            .onChange(of: state.flashOnTick) { enabled in
                if !enabled { flashColor = nil }
            }
    }
}

/// Ethereum octahedron mark (the Ξ glyph reads as a hamburger icon at small sizes).
private struct EthDiamond: View {
    var color: Color
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            Path { p in
                // top pyramid
                p.move(to: CGPoint(x: 0.5 * w, y: 0.04 * h))
                p.addLine(to: CGPoint(x: 0.82 * w, y: 0.42 * h))
                p.addLine(to: CGPoint(x: 0.5 * w, y: 0.58 * h))
                p.addLine(to: CGPoint(x: 0.18 * w, y: 0.42 * h))
                p.closeSubpath()
                // bottom pyramid
                p.move(to: CGPoint(x: 0.5 * w, y: 0.66 * h))
                p.addLine(to: CGPoint(x: 0.80 * w, y: 0.54 * h))
                p.addLine(to: CGPoint(x: 0.5 * w, y: 0.96 * h))
                p.addLine(to: CGPoint(x: 0.20 * w, y: 0.54 * h))
                p.closeSubpath()
            }
            .fill(color)
        }
    }
}
