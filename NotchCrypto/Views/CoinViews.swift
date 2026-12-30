import SwiftUI

// MARK: - Coin row (Top Coins list)

struct CoinRow: View {
    @EnvironmentObject var state: NotchState
    var coin: Coin
    var showStar: Bool = true

    var body: some View {
        HStack(spacing: 10) {
            Text("\(coin.rank ?? 0)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DS.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 32, alignment: .trailing)

            CoinAvatar(coin: coin, size: 28)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(coin.name)
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                    Text(coin.upperSymbol)
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(DS.textTertiary)
                }
                Text(Fmt.compactMoney(coin.marketCap ?? 0, currency: state.currency) + " mcap")
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
            }
            .frame(width: 118, alignment: .leading)

            Spacer(minLength: 4)

            SparklineView(values: Array(coin.sparkline.suffix(20)),
                          color: DS.changeColor(coin.priceChange24h),
                          lineWidth: 1.3, showArea: false, showEndDot: false)
                .frame(width: 64, height: 20)

            VStack(alignment: .trailing, spacing: 1) {
                FlashPriceText(text: Fmt.compactPrice(coin.currentPrice, currency: state.currency),
                               tickID: state.tickID[coin.id] ?? 0,
                               up: state.tickUp[coin.id] ?? true, fontSize: 12.5, weight: .semibold)
                Text(Fmt.percent(coin.priceChange24h))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DS.changeColor(coin.priceChange24h))
            }
            .frame(width: 86, alignment: .trailing)

            if showStar {
                Button { state.toggleWatchlist(coin) } label: {
                    Image(systemName: state.watchlist.contains(coin.id) ? "star.fill" : "star")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(state.watchlist.contains(coin.id) ? DS.yellow : DS.textTertiary)
                }
                .buttonStyle(.plain)
                .frame(width: 22)
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(state.selectedCoinId == coin.id ? DS.fillSubtle : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { state.selectCoin(coin) }
    }
}

// MARK: - Coin detail (chart + stats + analysis)

struct CoinDetailView: View {
    @EnvironmentObject var state: NotchState
    var coin: Coin

    private var series: [Double] {
        state.detailSeries.count >= 8 ? state.detailSeries : coin.sparkline
    }
    private var analysis: CoinAnalysis { CoinAnalysis.analyze(series: series) }
    private var seriesChange: Double {
        guard let f = series.first, let l = series.last, f > 0 else { return 0 }
        return (l - f) / f * 100
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // header row
            HStack(spacing: 10) {
                Button { state.closeDetail() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
                        Text("All coins").font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(DS.textPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(DS.fillSubtle)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                CoinAvatar(coin: coin, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 5) {
                        Text(coin.name).font(.system(size: 15, weight: .bold)).foregroundStyle(DS.textPrimary)
                        Text(coin.upperSymbol).font(.system(size: 10, weight: .bold)).foregroundStyle(DS.textTertiary)
                    }
                    Text("Rank #\(coin.rank ?? 0) · \(Fmt.compactMoney(coin.marketCap ?? 0, currency: state.currency)) mcap")
                        .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    FlashPriceText(text: Fmt.price(coin.currentPrice, currency: state.currency),
                                   tickID: state.tickID[coin.id] ?? 0,
                                   up: state.tickUp[coin.id] ?? true, fontSize: 18)
                    Text(Fmt.percent(seriesChange) + " · " + state.detailRange.rawValue)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DS.changeColor(seriesChange))
                }
                Button { state.toggleWatchlist(coin) } label: {
                    Image(systemName: state.watchlist.contains(coin.id) ? "star.fill" : "star")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(state.watchlist.contains(coin.id) ? DS.yellow : DS.textSecondary)
                        .padding(7)
                        .background(DS.fillSubtle).clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            // chart + range
            VStack(spacing: 6) {
                AreaChartView(values: series,
                              color: seriesChange >= 0 ? (coin.id == "bitcoin" ? DS.orange : DS.green) : DS.red,
                              currency: state.currency)
                    .frame(height: 142)
                HStack {
                    Text("High \(Fmt.compactPrice(series.max() ?? 0, currency: state.currency))")
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(ChartRange.allCases) { r in
                            Button { state.setDetailRange(r) } label: {
                                Text(r.rawValue)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(state.detailRange == r ? DS.onAccent : DS.textSecondary)
                                    .padding(.horizontal, 9).padding(.vertical, 4)
                                    .background(state.detailRange == r ? DS.accentFill : DS.inputBg)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer()
                    Text("Low \(Fmt.compactPrice(series.min() ?? 0, currency: state.currency))")
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                }
            }
            .padding(12)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous).strokeBorder(DS.cardBorder, lineWidth: 0.75))

            // stats + analysis
            HStack(spacing: 8) {
                StatTile(title: "Market Cap", value: Fmt.compactMoney(coin.marketCap ?? 0, currency: state.currency),
                         icon: "chart.pie.fill")
                StatTile(title: "24h Volume", value: Fmt.compactMoney(coin.totalVolume ?? 0, currency: state.currency),
                         icon: "arrow.left.arrow.right")
                StatTile(title: "Circulating", value: Fmt.supply(coin.circulatingSupply),
                         icon: "circles.hexagongrid.fill")
                StatTile(title: "All-Time High", value: Fmt.compactPrice(coin.ath ?? 0, currency: state.currency),
                         icon: "flag.fill")
                VStack(alignment: .leading, spacing: 4) {
                    DS.cardLabel("Signal", icon: "waveform.path.ecg")
                    HStack(spacing: 5) {
                        Text("\(analysis.signalScore)")
                            .font(.system(size: 17, weight: .bold)).foregroundStyle(analysis.signalColor)
                        Text(analysis.signalLabel)
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(DS.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(DS.track)
                            RoundedRectangle(cornerRadius: 3).fill(analysis.signalColor.gradient)
                                .frame(width: geo.size.width * CGFloat(analysis.signalScore) / 100)
                        }
                    }
                    .frame(height: 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetCard()
            }

            // analysis strip
            HStack(spacing: 8) {
                AnalysisChip(title: "Momentum", value: Fmt.percent(analysis.momentumPct),
                             note: analysis.momentumLabel, color: DS.changeColor(analysis.momentumPct))
                AnalysisChip(title: "RSI (14)", value: String(format: "%.0f", analysis.rsi),
                             note: analysis.rsiLabel,
                             color: analysis.rsi > 70 ? DS.red : (analysis.rsi < 30 ? DS.green : DS.textPrimary))
                AnalysisChip(title: "Volatility", value: String(format: "%.2f%%", analysis.volatilityPct),
                             note: analysis.volatilityLabel, color: DS.textPrimary)
                AnalysisChip(title: "Trend", value: Fmt.percent(analysis.trendSlopePct),
                             note: analysis.trendSlopePct >= 0 ? "Uptrend slope" : "Downtrend slope",
                             color: DS.changeColor(analysis.trendSlopePct))
                if state.isLoadingDetail {
                    ProgressView().controlSize(.small)
                }
            }

            // range position + distance from ATH fill the panel like the reference pages
            HStack(spacing: 8) {
                rangeCard
                athCard
            }
        }
    }

    private var rangeFraction: CGFloat {
        let lo = coin.low24h ?? (series.min() ?? 0)
        let hi = coin.high24h ?? (series.max() ?? coin.currentPrice)
        guard hi > lo else { return 0.5 }
        return CGFloat(min(max((coin.currentPrice - lo) / (hi - lo), 0), 1))
    }

    private var rangeCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            DS.cardLabel("24h Range", icon: "arrow.left.arrow.right")
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(DS.track).frame(height: 6)
                    RoundedRectangle(cornerRadius: 3).fill(coin.accent.gradient)
                        .frame(width: geo.size.width * rangeFraction, height: 6)
                    Circle().fill(.white).frame(width: 11, height: 11)
                        .overlay(Circle().stroke(coin.accent, lineWidth: 2))
                        .offset(x: geo.size.width * rangeFraction - 5.5, y: -2.5)
                }
            }
            .frame(height: 12)
            HStack {
                Text(Fmt.compactPrice(coin.low24h ?? (series.min() ?? 0), currency: state.currency))
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textSecondary)
                Spacer()
                Text("now \(Fmt.compactPrice(coin.currentPrice, currency: state.currency))")
                    .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(DS.textPrimary)
                Spacer()
                Text(Fmt.compactPrice(coin.high24h ?? (series.max() ?? 0), currency: state.currency))
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCard()
    }

    private var athCard: some View {
        let ath = coin.ath ?? 0
        let dist = ath > 0 ? (coin.currentPrice - ath) / ath * 100 : 0
        return VStack(alignment: .leading, spacing: 4) {
            DS.cardLabel("Distance from ATH", icon: "flag.fill")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.percent(dist))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(dist >= 0 ? DS.green : DS.red)
                Text("ATH \(Fmt.compactPrice(ath, currency: state.currency))")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(DS.textSecondary)
            }
            Text(dist >= -5 ? "Trading at all-time highs." : dist >= -25 ? "Consolidating below the highs." : "Well below the highs — deeper drawdown.")
                .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCard()
    }
}

private struct StatTile: View {
    var title: String
    var value: String
    var icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            DS.cardLabel(title, icon: icon)
            Text(value).font(.system(size: 14.5, weight: .bold)).foregroundStyle(DS.textPrimary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCard()
    }
}

private struct AnalysisChip: View {
    var title: String
    var value: String
    var note: String
    var color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 8, weight: .semibold)).tracking(1.0).foregroundStyle(DS.textTertiary)
            Text(value).font(.system(size: 14, weight: .bold)).foregroundStyle(color)
            Text(note).font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DS.cardBorder, lineWidth: 0.75))
    }
}
