import SwiftUI

/// The six reference widgets, reimagined for crypto:
/// SCREEN TIME -> Market Cap · REVENUE -> Bitcoin · SYSTEM rings -> Market health
/// VISITORS -> BTC 7d chart · CLAUDE -> Ethereum bars · WEATHER -> Fear & Greed
struct WidgetGrid: View {
    @EnvironmentObject var state: NotchState

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                MarketCapCard()
                BitcoinCard()
                HealthRingsCard()
            }
            HStack(spacing: 8) {
                BtcChartCard()
                EthereumCard()
                FearGreedCard()
            }
        }
    }
}

// MARK: - Market cap (bars like SCREEN TIME)

private struct MarketCapCard: View {
    @EnvironmentObject var state: NotchState
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                DS.cardLabel("Market Cap", icon: "chart.bar.fill")
                Spacer()
                Text("24h").font(.system(size: 8, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            DS.bigValue(Fmt.compactMoney(state.snapshot.global.totalMarketCapUSD, currency: state.currency))
            HStack(spacing: 3) {
                Image(systemName: state.snapshot.global.marketChange24h >= 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.system(size: 8, weight: .bold))
                Text(Fmt.percent(state.snapshot.global.marketChange24h) + "  24h")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(DS.changeColor(state.snapshot.global.marketChange24h))
            Spacer(minLength: 2)
            let bars = CryptoService.series(seedText: "mcapbars", points: 18,
                                            start: state.snapshot.global.totalMarketCapUSD * 0.94,
                                            end: state.snapshot.global.totalMarketCapUSD)
            BarSparkView(values: bars.map { $0 / 1e12 }, color: .white)
                .frame(height: 26)
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .widgetCard()
    }
}

// MARK: - Bitcoin hero (like REVENUE)

private struct BitcoinCard: View {
    @EnvironmentObject var state: NotchState
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                DS.cardLabel("Bitcoin", icon: "bitcoinsign.circle.fill")
                Spacer()
                Text("BTC · #1").font(.system(size: 8, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            if let btc = state.btc {
                FlashPriceText(text: Fmt.compactPrice(btc.currentPrice, currency: state.currency),
                               tickID: state.tickID[btc.id] ?? 0, up: state.tickUp[btc.id] ?? true, fontSize: 20)
                HStack(spacing: 3) {
                    Image(systemName: (btc.priceChange24h ?? 0) >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 8, weight: .bold))
                    Text(Fmt.percent(btc.priceChange24h) + "  24h")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("· ATH \(Fmt.compactPrice(btc.ath ?? 0, currency: state.currency))")
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                }
                .foregroundStyle(DS.changeColor(btc.priceChange24h))
                Spacer(minLength: 2)
                // dominance strip
                HStack(spacing: 6) {
                    Text("BTC.D \(String(format: "%.1f%%", state.snapshot.global.btcDominance))")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(DS.orange)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Fmt.compactMoney(state.snapshot.global.totalVolumeUSD, currency: state.currency) + " vol")
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                        .lineLimit(1)
                }
                GeometryReader { geo in
                    let btcFrac = CGFloat(min(max(state.snapshot.global.btcDominance / 100, 0.02), 0.98))
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.10))
                        RoundedRectangle(cornerRadius: 3).fill(DS.orange.gradient)
                            .frame(width: geo.size.width * btcFrac)
                    }
                    .frame(height: 6)
                }
                .frame(height: 6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .widgetCard()
        .contentShape(RoundedRectangle(cornerRadius: DS.cardRadius))
        .onTapGesture { if let btc = state.btc { state.selectCoin(btc) } }
    }
}

// MARK: - Health rings (like SYSTEM 17/56/90)

private struct HealthRingsCard: View {
    @EnvironmentObject var state: NotchState
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                DS.cardLabel("Market Health", icon: "heart.text.square.fill")
                Spacer()
                Text(state.gainers > state.losers ? "Risk-on" : "Risk-off")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(state.gainers > state.losers ? DS.green : DS.red)
            }
            Spacer(minLength: 2)
            HStack(spacing: 6) {
                RingView(value: Double(state.snapshot.fearGreed.value), label: "Greed",
                         color: state.snapshot.fearGreed.color, size: 48)
                let breadth = state.coins.isEmpty ? 50.0 : Double(state.gainers) / Double(max(state.coins.count, 1)) * 100
                RingView(value: breadth, label: "Breadth",
                         color: breadth >= 50 ? DS.green : DS.red, size: 48)
                RingView(value: state.snapshot.global.btcDominance, label: "BTC Dom",
                         color: DS.orange, size: 48)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .widgetCard()
    }
}

// MARK: - BTC 7d chart (like VISITORS sparkline)

private struct BtcChartCard: View {
    @EnvironmentObject var state: NotchState
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                DS.cardLabel("Week Trend", icon: "chart.line.uptrend.xyaxis")
                Spacer()
                Text("live").font(.system(size: 8, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            if let btc = state.btc {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    FlashPriceText(text: Fmt.compactPrice(btc.currentPrice, currency: state.currency),
                                   tickID: state.tickID[btc.id] ?? 0, up: state.tickUp[btc.id] ?? true, fontSize: 17)
                    Text(Fmt.percent(btc.priceChange7d) + "  7d")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(DS.changeColor(btc.priceChange7d))
                }
                SparklineView(values: btc.sparkline,
                              color: (btc.priceChange7d ?? 0) >= 0 ? DS.orange : DS.red,
                              lineWidth: 2, showArea: true, showEndDot: true)
                    .frame(height: 38)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .widgetCard()
        .contentShape(RoundedRectangle(cornerRadius: DS.cardRadius))
        .onTapGesture { if let btc = state.btc { state.selectCoin(btc) } }
    }
}

// MARK: - Ethereum (bars like CLAUDE)

private struct EthereumCard: View {
    @EnvironmentObject var state: NotchState
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                DS.cardLabel("Ethereum", icon: "creditcard.fill")
                Spacer()
                Text("ETH · #2").font(.system(size: 8, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            if let eth = state.eth {
                FlashPriceText(text: Fmt.compactPrice(eth.currentPrice, currency: state.currency),
                               tickID: state.tickID[eth.id] ?? 0, up: state.tickUp[eth.id] ?? true, fontSize: 20)
                HStack(spacing: 3) {
                    Image(systemName: (eth.priceChange24h ?? 0) >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 8, weight: .bold))
                    Text(Fmt.percent(eth.priceChange24h) + "  24h")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("· \(Fmt.percent(eth.priceChange7d)) 7d")
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                }
                .foregroundStyle(DS.changeColor(eth.priceChange24h))
                Spacer(minLength: 2)
                BarSparkView(values: Array(eth.sparkline.suffix(18)).map { $0 / 1000 },
                             color: Color(red: 0.49, green: 0.545, blue: 0.945))
                    .frame(height: 22)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .widgetCard()
        .contentShape(RoundedRectangle(cornerRadius: DS.cardRadius))
        .onTapGesture { if let eth = state.eth { state.selectCoin(eth) } }
    }
}

// MARK: - Fear & Greed gauge (like WEATHER 25°)

private struct FearGreedCard: View {
    @EnvironmentObject var state: NotchState
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                DS.cardLabel("Fear & Greed", icon: "gauge.medium")
                Spacer()
                Text("index").font(.system(size: 8, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(state.snapshot.fearGreed.value)")
                            .font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                        Text(state.snapshot.fearGreed.shortLabel)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(state.snapshot.fearGreed.color)
                    }
                    DS.subLabel("Updated today")
                    DS.subLabel("\(Fmt.compactMoney(state.snapshot.global.totalVolumeUSD, currency: state.currency)) vol 24h", size: 8.5)
                }
                Spacer(minLength: 2)
                GaugeView(value: state.snapshot.fearGreed.value, size: 84)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .widgetCard()
    }
}
