import Foundation
import SwiftUI

enum ChartRange: String, CaseIterable, Identifiable {
    case h24 = "24H"
    case d7 = "7D"
    case d30 = "30D"
    case y1 = "1Y"
    var id: String { rawValue }
    var days: Int {
        switch self {
        case .h24: return 1
        case .d7: return 7
        case .d30: return 30
        case .y1: return 365
        }
    }
}

struct CoinAnalysis {
    var momentumPct: Double        // first -> last of the series
    var rsi: Double                // 0...100, simple 14-period RSI
    var volatilityPct: Double      // stdev of returns, % per step
    var trendSlopePct: Double      // regression slope normalised to series length
    var signalScore: Int           // 0...100 composite
    var signalLabel: String
    var momentumLabel: String
    var volatilityLabel: String
    var rsiLabel: String

    static func analyze(series input: [Double]) -> CoinAnalysis {
        let s: [Double]
        if input.count > 96 {
            let step = input.count / 96
            s = input.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        } else { s = input }
        guard s.count >= 8, let first = s.first, let last = s.last, first > 0 else {
            return CoinAnalysis(momentumPct: 0, rsi: 50, volatilityPct: 0, trendSlopePct: 0,
                                signalScore: 50, signalLabel: "Neutral", momentumLabel: "Flat",
                                volatilityLabel: "—", rsiLabel: "Neutral")
        }
        let momentum = (last - first) / first * 100

        // RSI (14)
        var gains = 0.0, losses = 0.0, counted = 0
        for i in max(1, s.count - 14)..<s.count {
            let d = s[i] - s[i - 1]
            if d > 0 { gains += d } else { losses -= d }
            counted += 1
        }
        let avgGain = gains / Double(max(counted, 1))
        let avgLoss = losses / Double(max(counted, 1))
        let rsi = avgLoss == 0 ? 100.0 : 100 - 100 / (1 + avgGain / avgLoss)

        // Volatility: stdev of step returns
        var rets: [Double] = []
        for i in 1..<s.count where s[i - 1] > 0 { rets.append((s[i] - s[i - 1]) / s[i - 1] * 100) }
        let mean = rets.reduce(0, +) / Double(max(rets.count, 1))
        let variance = rets.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(max(rets.count, 1))
        let vol = variance.squareRoot()

        // Least-squares slope, scaled to "total drift over the window"
        let n = Double(s.count)
        let meanX = (n - 1) / 2
        let meanY = s.reduce(0, +) / n
        var num = 0.0, den = 0.0
        for (i, v) in s.enumerated() {
            let dx = Double(i) - meanX
            num += dx * (v - meanY); den += dx * dx
        }
        let slopePerStep = den == 0 ? 0 : num / den
        let trend = meanY == 0 ? 0 : slopePerStep * n / meanY * 100

        // Composite signal
        var score = 50.0
        score += max(-22, min(22, momentum * 1.6))
        score += max(-12, min(12, trend * 1.1))
        score += (rsi - 50) * 0.35
        if rsi > 78 { score -= 8 }       // overbought penalty
        if rsi < 22 { score += 6 }       // oversold bounce
        let clamped = Int(max(2, min(98, score.rounded())))

        let signal: String
        switch clamped {
        case 70...: signal = "Strong Bullish"
        case 58..<70: signal = "Bullish"
        case 43..<58: signal = "Neutral"
        case 30..<43: signal = "Bearish"
        default: signal = "Strong Bearish"
        }
        let momLabel: String
        switch momentum {
        case 5...: momLabel = "Strong uptrend"
        case 0.5..<5: momLabel = "Rising"
        case -0.5..<0.5: momLabel = "Sideways"
        case -5..<(-0.5): momLabel = "Falling"
        default: momLabel = "Sharp downtrend"
        }
        let volLabel: String
        switch vol {
        case ..<0.35: volLabel = "Calm"
        case ..<0.9: volLabel = "Moderate"
        case ..<1.8: volLabel = "Elevated"
        default: volLabel = "High"
        }
        let rsiLabel: String
        switch rsi {
        case 70...: rsiLabel = "Overbought"
        case 55..<70: rsiLabel = "Bullish zone"
        case 45..<55: rsiLabel = "Neutral"
        case 30..<45: rsiLabel = "Weak"
        default: rsiLabel = "Oversold"
        }

        return CoinAnalysis(momentumPct: momentum, rsi: rsi, volatilityPct: vol,
                            trendSlopePct: trend, signalScore: clamped, signalLabel: signal,
                            momentumLabel: momLabel, volatilityLabel: volLabel, rsiLabel: rsiLabel)
    }

    var signalColor: Color {
        switch signalScore {
        case 58...: return DS.green
        case 43..<58: return DS.yellow
        default: return DS.red
        }
    }
}
