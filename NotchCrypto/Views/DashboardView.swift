import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var state: NotchState
    @State private var livePulse = false

    var body: some View {
        VStack(spacing: 0) {
            header
            dateRow
            content
            BottomToolbar()
        }
        .padding(.horizontal, 14)
        .padding(.top, 9)
        .padding(.bottom, 10)
    }

    // MARK: Header — reference: ⌂ Home .... 98% ⚙ ×

    private var header: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(DS.accentFill).frame(width: 21, height: 21)
                Image(systemName: "house.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(DS.onAccent)
            }
            Text(state.selectedCoin != nil ? state.selectedCoin!.name : state.tab.rawValue)
                .font(.system(size: 13, weight: .bold)).foregroundStyle(DS.textPrimary)
            if let coin = state.selectedCoin {
                Text(coin.upperSymbol).font(.system(size: 9, weight: .bold)).foregroundStyle(DS.textTertiary)
            }
            Spacer()
            // realtime / sync status pill
            HStack(spacing: 5) {
                Circle()
                    .fill(statusColor.opacity(state.realtimeStatus.isLive ? (livePulse ? 1 : 0.35) : 1))
                    .frame(width: 6, height: 6)
                Text(statusLabel)
                    .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(DS.textSecondary)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(DS.inputBg).clipShape(Capsule())
            .help("Realtime prices stream over websocket between full market syncs")
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { livePulse = true }
            }

            Button {
                Task { await state.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.textPrimary.opacity(0.85))
                    .rotationEffect(.degrees(state.isRefreshing ? 360 : 0))
            }
            .buttonStyle(.plain)
            .help("Refresh prices")

            Button { state.collapse() } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(DS.textPrimary.opacity(0.85))
            }
            .buttonStyle(.plain)
            .help("Collapse to notch (Esc)")
        }
    }

    private var statusColor: Color {
        if state.realtimeStatus.isLive { return DS.green }
        if case .connecting = state.realtimeStatus { return DS.yellow }
        if case .reconnecting = state.realtimeStatus { return DS.yellow }
        return state.snapshot.isLive ? DS.green : DS.yellow
    }

    private var statusLabel: String {
        switch state.realtimeStatus {
        case .live:
            return state.realtimeStatus.label
        case .connecting:
            return "Connecting…"
        case .reconnecting:
            return "Reconnecting…"
        case .stopped:
            return state.isRefreshing ? "Syncing…" : (state.snapshot.isLive ? "Live · polling" : "Demo")
        }
    }

    private var dateRow: some View {
        HStack {
            Text(Self.dateText)
                .font(.system(size: 10, weight: .medium)).foregroundStyle(DS.textSecondary)
            Spacer()
            // Counts up every second so you can see ticks arriving in realtime.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text("Updated \(Fmt.relativeTime(state.lastTickAt ?? state.snapshot.updatedAt, relativeTo: context.date))  ·  \(state.currency.rawValue)")
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 9)
    }

    private static var dateText: String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMMM d"
        return f.string(from: Date())
    }

    // MARK: Content per tab / detail

    @ViewBuilder
    private var content: some View {
        if let coin = state.selectedCoin {
            CoinDetailView(coin: coin)
                .transition(.opacity.combined(with: .move(edge: .trailing)))
        } else {
            switch state.tab {
            case .home:
                homeContent
            case .markets:
                marketsContent
            case .watchlist:
                watchlistContent
            case .analysis:
                analysisContent
            case .settings:
                settingsContent
            }
        }
    }

    private var homeContent: some View {
        VStack(spacing: 8) {
            WidgetGrid()
            VStack(spacing: 8) {
                HStack {
                    DS.cardLabel("Top Coins", icon: "crown.fill")
                    Spacer()
                    searchField
                }
                VStack(spacing: 0) {
                    ForEach(Array(state.displayCoins.prefix(4))) { coin in
                        CoinRow(coin: coin)
                        if coin.id != state.displayCoins.prefix(4).last?.id {
                            Divider().background(DS.divider).padding(.leading, 52)
                        }
                    }
                    if state.displayCoins.isEmpty && state.isSearchingRemote {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Searching all listed coins…")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(DS.textSecondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                    } else if state.displayCoins.isEmpty {
                        Text("No coins match “\(state.searchText)”")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(DS.textSecondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                    }
                }
                .widgetCardPaddingOnly()
            }
        }
    }

    private var marketsContent: some View {
        VStack(spacing: 8) {
            if let slot = state.pickingMainSlot {
                HStack(spacing: 8) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(DS.orange)
                    Text("Choose the \(slot.title) main coin — tap any coin to set it")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Button { state.cancelPickingMainCoin() } label: {
                        Text("Cancel")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(DS.textPrimary)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(DS.fillStrong).clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel choosing main coin")
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(DS.fillSubtle)
                .clipShape(Capsule())
            }
            HStack {
                DS.cardLabel("All Markets", icon: "chart.bar.fill")
                Spacer()
                Text("\(state.coins.count) coins · sorted by market cap")
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
                searchField
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(state.displayCoins.enumerated()), id: \.offset) { i, coin in
                        CoinRow(coin: coin)
                        if i < state.displayCoins.count - 1 {
                            Divider().background(DS.divider).padding(.leading, 52)
                        }
                    }
                    if state.displayCoins.isEmpty && state.isSearchingRemote {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Searching all listed coins…")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(DS.textSecondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                    } else if state.displayCoins.isEmpty {
                        Text("No coins match “\(state.searchText)” — try a name or symbol")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(DS.textSecondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                    }
                }
                .widgetCardPaddingOnly()
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var watchlistContent: some View {
        VStack(spacing: 8) {
            HStack {
                DS.cardLabel("Watchlist", icon: "star.fill")
                Spacer()
                Text("\(state.watchlistCoins.count) pinned · tap ☆ on any coin")
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            if state.watchlistCoins.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "star").font(.system(size: 26)).foregroundStyle(DS.textTertiary)
                    Text("Nothing pinned yet").font(.system(size: 12, weight: .semibold)).foregroundStyle(DS.textPrimary)
                    Text("Tap the star next to any coin to pin it here.")
                        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(DS.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .widgetCardPaddingOnly()
            } else {
                VStack(spacing: 0) {
                    ForEach(state.watchlistCoins) { coin in
                        CoinRow(coin: coin)
                        Divider().background(DS.divider).padding(.leading, 52)
                    }
                }
                .widgetCardPaddingOnly()
                marketsStrip
                Spacer(minLength: 0)
            }
        }
    }

    private var marketsStrip: some View {
        HStack(spacing: 8) {
            MiniStat(title: "Advancers", value: "\(state.gainers)", color: DS.green, icon: "arrow.up.forward")
            MiniStat(title: "Decliners", value: "\(state.losers)", color: DS.red, icon: "arrow.down.forward")
            MiniStat(title: "Total Volume 24h", value: Fmt.compactMoney(state.snapshot.global.totalVolumeUSD, currency: state.currency), color: DS.textPrimary, icon: "arrow.left.arrow.right")
            MiniStat(title: "BTC Dominance", value: String(format: "%.1f%%", state.snapshot.global.btcDominance), color: DS.orange, icon: "bitcoinsign.circle.fill")
        }
    }

    private var analysisContent: some View {
        VStack(spacing: 7) {
            HStack {
                DS.cardLabel("Market Analysis", icon: "gauge.with.dots.needle.50percent")
                Spacer()
                Text("Computed from live prices").font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            HStack(spacing: 8) {
                MiniStat(title: "Market Breadth", value: "\(state.gainers)↑ · \(state.losers)↓",
                         color: state.gainers >= state.losers ? DS.green : DS.red, icon: "chart.line.uptrend.xyaxis")
                MiniStat(title: "Avg 24h Change", value: Fmt.percent(avgChange), color: DS.changeColor(avgChange), icon: "percent")
                MiniStat(title: "Best Performer", value: bestCoin.map { "\($0.upperSymbol) \(Fmt.percent($0.priceChange24h))" } ?? "—",
                         color: DS.green, icon: "trophy.fill")
                MiniStat(title: "Worst Performer", value: worstCoin.map { "\($0.upperSymbol) \(Fmt.percent($0.priceChange24h))" } ?? "—",
                         color: DS.red, icon: "arrow.down.circle.fill")
            }
            // ranked momentum bars
            VStack(alignment: .leading, spacing: 5) {
                DS.cardLabel("7-Day Momentum", icon: "bolt.fill")
                ForEach(Array(state.coins.prefix(6))) { coin in
                    HStack(spacing: 8) {
                        CoinAvatar(coin: coin, size: 18)
                        Text(coin.upperSymbol).font(.system(size: 10, weight: .bold)).foregroundStyle(DS.textPrimary).frame(width: 44, alignment: .leading)
                        GeometryReader { geo in
                            let v = min(abs(coin.priceChange7d ?? 0), 25)
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 3).fill(DS.track)
                                RoundedRectangle(cornerRadius: 3).fill(DS.changeColor(coin.priceChange7d).gradient)
                                    .frame(width: geo.size.width * CGFloat(v / 25))
                            }
                        }
                        .frame(height: 7)
                        Text(Fmt.percent(coin.priceChange7d))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(DS.changeColor(coin.priceChange7d))
                            .frame(width: 52, alignment: .trailing)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { state.selectCoin(coin) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetCardPaddingOnly()
            HStack(spacing: 8) {
                fearCardSmall
                dominanceCard
            }
            heatmapStrip
        }
    }

    private var heatmapStrip: some View {
        VStack(alignment: .leading, spacing: 7) {
            DS.cardLabel("24h Heatmap", icon: "square.grid.3x3.fill")
            HStack(spacing: 5) {
                ForEach(Array(state.coins.prefix(12))) { coin in
                    let ch = coin.priceChange24h ?? 0
                    VStack(spacing: 2) {
                        CoinAvatar(coin: coin, size: 18)
                        Text(coin.upperSymbol)
                            .font(.system(size: 8.5, weight: .bold)).foregroundStyle(DS.textPrimary).lineLimit(1)
                        Text(Fmt.percent(ch))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(ch >= 0 ? DS.green : DS.red)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((ch >= 0 ? DS.green : DS.red).opacity(ch >= 0 ? 0.14 : 0.16)))
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onTapGesture { state.selectCoin(coin) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCardPaddingOnly()
    }

    private var avgChange: Double {
        let vals = state.coins.compactMap(\.priceChange24h)
        guard !vals.isEmpty else { return 0 }
        return vals.reduce(0, +) / Double(vals.count)
    }
    private var bestCoin: Coin? { state.coins.max { ($0.priceChange24h ?? -99) < ($1.priceChange24h ?? -99) } }
    private var worstCoin: Coin? { state.coins.min { ($0.priceChange24h ?? 99) < ($1.priceChange24h ?? 99) } }

    private var fearCardSmall: some View {
        HStack(spacing: 10) {
            GaugeView(value: state.snapshot.fearGreed.value, size: 76)
            VStack(alignment: .leading, spacing: 2) {
                DS.cardLabel("Sentiment", icon: "face.smiling.fill")
                Text("\(state.snapshot.fearGreed.value) · \(state.snapshot.fearGreed.classification)")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(DS.textPrimary)
                Text(state.snapshot.fearGreed.value < 25 ? "Extreme fear often marks accumulation zones."
                    : state.snapshot.fearGreed.value > 75 ? "Extreme greed — caution on chasing."
                    : "Balanced sentiment across the market.")
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCard()
    }

    private var dominanceCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            DS.cardLabel("Dominance", icon: "pie.chart.fill")
            HStack(spacing: 10) {
                RingView(value: state.snapshot.global.btcDominance, label: "BTC", color: DS.orange, size: 46)
                RingView(value: state.snapshot.global.ethDominance, label: "ETH", color: Color(red: 0.49, green: 0.545, blue: 0.945), size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Others").font(.system(size: 9, weight: .semibold)).foregroundStyle(DS.textSecondary)
                    Text(String(format: "%.1f%%", max(100 - state.snapshot.global.btcDominance - state.snapshot.global.ethDominance, 0)))
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(DS.textPrimary)
                    Text("Altcoin share of total mcap").font(.system(size: 9, weight: .medium)).foregroundStyle(DS.textTertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCard()
    }

    private var settingsContent: some View {
        ScrollView(.vertical) {
        VStack(spacing: 7) {
            HStack {
                DS.cardLabel("Settings", icon: "gearshape.fill")
                Spacer()
                Text(state.snapshot.isLive ? "Live feed connected" : "Demo feed — check connection")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(state.snapshot.isLive ? DS.green : DS.yellow)
            }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    DS.cardLabel("Currency", icon: "dollarsign.circle.fill")
                    HStack(spacing: 5) {
                        ForEach(CryptoCurrency.allCases) { c in
                            Button { state.setCurrency(c) } label: {
                                Text("\(c.symbol) \(c.rawValue)")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(state.currency == c ? DS.onAccent : DS.textPrimary)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(state.currency == c ? DS.accentFill : DS.fillSubtle)
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).widgetCardPaddingOnly()

                VStack(alignment: .leading, spacing: 6) {
                    DS.cardLabel("Full sync", icon: "arrow.clockwise")
                    HStack(spacing: 5) {
                        ForEach([30, 60, 120], id: \.self) { s in
                            Button { state.refreshSeconds = s } label: {
                                Text("\(s)s")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(state.refreshSeconds == s ? DS.onAccent : DS.textPrimary)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(state.refreshSeconds == s ? DS.accentFill : DS.fillSubtle)
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).widgetCardPaddingOnly()

                VStack(alignment: .leading, spacing: 6) {
                    DS.cardLabel("Appearance", icon: "paintpalette.fill")
                    HStack(spacing: 5) {
                        ForEach(AppTheme.allCases) { theme in
                            Button { state.appTheme = theme } label: {
                                Text(theme.rawValue)
                                    .font(.system(size: 11, weight: .bold))
                                    .lineLimit(1)
                                    .foregroundStyle(state.appTheme == theme ? DS.onAccent : DS.textPrimary)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(state.appTheme == theme ? DS.accentFill : DS.fillSubtle)
                                .clipShape(Capsule())
                            }.buttonStyle(.plain)
                            .accessibilityLabel("\(theme.rawValue) theme")
                            .accessibilityValue(state.appTheme == theme ? "Selected" : "")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).widgetCardPaddingOnly()
            }
            mainCoinsCard
            VStack(alignment: .leading, spacing: 6) {
                DS.cardLabel("About", icon: "info.circle.fill")
                Text("Live crypto prices, market cap, dominance, sentiment & per-coin analysis from your notch. Realtime websocket (Binance → Coinbase fallback) plus periodic full syncs. Hover to expand, Esc to collapse. Not financial advice.")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button {
                        Task { await state.refresh() }
                    } label: {
                        Label("Refresh now", systemImage: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.onAccent)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(DS.accentFill).clipShape(Capsule())
                    }.buttonStyle(.plain)
                    Button { NSApplication.shared.terminate(nil) } label: {
                        Label("Quit NotchCrypto", systemImage: "power")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.textPrimary)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(DS.fillStrong).clipShape(Capsule())
                    }.buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).widgetCardPaddingOnly()

            HStack(spacing: 8) {
                // Feed status
                VStack(alignment: .leading, spacing: 6) {
                    DS.cardLabel("Data Feed", icon: "antenna.radiowaves.left.and.right")
                    HStack(spacing: 12) {
                        statusRow("Realtime", state.realtimeStatus.label,
                                  color: state.realtimeStatus.isLive ? DS.green : DS.yellow)
                        statusRow("Full sync", state.snapshot.isLive ? "CoinGecko" : "Demo snapshot",
                                  color: state.snapshot.isLive ? DS.green : DS.yellow)
                        statusRow("Updated", Fmt.relativeTime(state.lastTickAt ?? state.snapshot.updatedAt), color: DS.textPrimary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).widgetCardPaddingOnly()

                // Behaviour toggles
                VStack(alignment: .leading, spacing: 8) {
                    DS.cardLabel("Panel Behaviour", icon: "cursorarrow.click.2")
                    settingsToggle(title: "Hover to expand",
                                   subtitle: "Move the pointer over the notch",
                                   isOn: state.hoverToExpand) { state.hoverToExpand.toggle() }
                    settingsToggle(title: "Flash on tick",
                                   subtitle: "Green/red flash as prices move",
                                   isOn: state.flashOnTick) { state.flashOnTick.toggle() }
                }
                .frame(maxWidth: .infinity, alignment: .leading).widgetCardPaddingOnly()
            }

            HStack(spacing: 8) {
                shortcutRow(keys: "Hover notch", action: "Expand panel")
                shortcutRow(keys: "Esc / move away", action: "Collapse")
                shortcutRow(keys: "Click notch", action: "Expand / collapse")
                shortcutRow(keys: "Menu bar ₿", action: "Toggle + quit")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Main coins (featured left/right trackers in the notch strip)

    private var mainCoinsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DS.cardLabel("Main Coins", icon: "star.circle.fill")
                Spacer()
                Text("either side of the notch camera")
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
            }
            HStack(spacing: 8) {
                mainCoinSlot(.left)
                mainCoinSlot(.right)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).widgetCardPaddingOnly()
    }

    private func mainCoinSlot(_ slot: MainSlot) -> some View {
        let coin = slot == .left ? state.mainLeft : state.mainRight
        let currentId = slot == .left ? state.mainLeftId : state.mainRightId
        let title = slot == .left ? "Left main" : "Right main"
        return VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 8, weight: .semibold)).tracking(1.0)
                .foregroundStyle(DS.textTertiary)
            HStack(spacing: 8) {
                if let coin { CoinAvatar(coin: coin, size: 26) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(coin?.name ?? "—")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(DS.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text(coin.map { "\($0.upperSymbol) · \(Fmt.compactPrice($0.currentPrice, currency: state.currency))" } ?? "")
                        .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Menu {
                    ForEach(Array(state.coins.prefix(10))) { c in
                        Button { state.assignMainCoin(slot, c) } label: {
                            if c.id == currentId {
                                Label("\(c.name) · \(c.upperSymbol)", systemImage: "checkmark")
                            } else {
                                Text("\(c.name) · \(c.upperSymbol)")
                            }
                        }
                    }
                    Divider()
                    Button { state.beginPickingMainCoin(slot) } label: {
                        Label("Browse all coins…", systemImage: "magnifyingglass")
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("Change")
                            .font(.system(size: 10.5, weight: .bold)).foregroundStyle(DS.textPrimary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold)).foregroundStyle(DS.textPrimary)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(DS.fillSubtle).clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .accessibilityLabel("Change \(title.lowercased()) coin")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(DS.inputBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func settingsToggle(title: String, subtitle: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(DS.textPrimary)
                Text(subtitle)
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(action: action) {
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule().fill(isOn ? DS.green : DS.fillStrong)
                        .frame(width: 40, height: 23)
                    Circle().fill(.white).frame(width: 19, height: 19).padding(2)
                }
            }.buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(isOn ? "On" : "Off")
        }
    }

    private func statusRow(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased()).font(.system(size: 7.5, weight: .semibold)).tracking(0.8).foregroundStyle(DS.textTertiary)
            Text(value).font(.system(size: 11.5, weight: .bold)).foregroundStyle(color).lineLimit(1)
        }
    }

    private func shortcutRow(keys: String, action: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(keys)
                .font(.system(size: 10.5, weight: .bold)).foregroundStyle(DS.textPrimary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(DS.fillSubtle).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(DS.cardBorder, lineWidth: 0.75))
            Text(action).font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCardPaddingOnly()
    }

    // MARK: Search

    private var searchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 9, weight: .semibold)).foregroundStyle(DS.textTertiary)
            TextField("Search coins", text: $state.searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .medium)).foregroundStyle(DS.textPrimary)
                .frame(width: 110)
            if !state.searchText.isEmpty {
                Button { state.searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 10)).foregroundStyle(DS.textTertiary)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(DS.inputBg)
        .clipShape(Capsule())
    }

    private static var unusedOne: Int { 0 }
}

// MARK: - Bottom toolbar (reference icon strip)

struct BottomToolbar: View {
    @EnvironmentObject var state: NotchState

    var body: some View {
        HStack(spacing: 2) {
            ForEach(NotchTab.allCases) { tab in
                Button {
                    state.closeDetail()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { state.tab = tab }
                } label: {
                    ZStack {
                        if state.tab == tab && state.selectedCoin == nil {
                            Circle().fill(DS.accentFill).frame(width: 26, height: 26)
                        }
                        Image(systemName: tab.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(state.tab == tab && state.selectedCoin == nil ? DS.onAccent : DS.textPrimary.opacity(0.62))
                    }
                    .frame(width: 34, height: 26)
                }
                .buttonStyle(.plain)
                .help(tab.rawValue)
            }

            Spacer(minLength: 12)

            Divider().frame(height: 16).background(DS.divider).padding(.horizontal, 4)

            Button {
                Task { await state.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.textPrimary.opacity(0.62)).frame(width: 30, height: 26)
            }.buttonStyle(.plain).help("Refresh")

            Button { state.tab = .settings; state.closeDetail() } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.textPrimary.opacity(0.62)).frame(width: 30, height: 26)
            }.buttonStyle(.plain).help("Settings")

            Button { state.collapse() } label: {
                Image(systemName: "chevron.up").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(DS.textPrimary.opacity(0.62)).frame(width: 30, height: 26)
            }.buttonStyle(.plain).help("Collapse")
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(DS.toolbarBg)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(DS.cardBorder, lineWidth: 0.75))
        .padding(.top, 8)
    }
}

// MARK: - Small pieces

private struct MiniStat: View {
    var title: String
    var value: String
    var color: Color
    var icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            DS.cardLabel(title, icon: icon)
            Text(value).font(.system(size: 14.5, weight: .bold)).foregroundStyle(color).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetCardPaddingOnly()
    }
}

private extension View {
    /// Card chrome without internal padding (rows/list bodies pad themselves).
    func widgetCardPaddingOnly() -> some View {
        self
            .padding(12)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous)
                .strokeBorder(DS.cardBorder, lineWidth: 0.75))
    }
}
