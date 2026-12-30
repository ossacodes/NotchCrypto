import SwiftUI
import Combine

enum NotchTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case markets = "Markets"
    case watchlist = "Watchlist"
    case analysis = "Analysis"
    case settings = "Settings"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .markets: return "chart.line.uptrend.xyaxis"
        case .watchlist: return "star.fill"
        case .analysis: return "gauge.with.dots.needle.50percent"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Single source of truth for the panel: market data + panel UI state.
@MainActor
final class NotchState: ObservableObject {
    static let shared = NotchState()

    // Market data
    @Published var snapshot: MarketSnapshot
    @Published var isRefreshing = false
    @Published var lastRefreshError: String?

    // Realtime websocket feed
    @Published var realtimeStatus: RealtimeStatus = .connecting
    @Published var tickID: [String: Int] = [:]
    @Published var tickUp: [String: Bool] = [:]
    @Published var lastTickAt: Date?
    private let realtime = RealtimeService()
    private var tickBuffer: [String: Double] = [:]          // coinId -> latest USD price
    private let tickLogPath: String? = ProcessInfo.processInfo.arguments
        .first(where: { $0.hasPrefix("--qa-ticklog=") })
        .map { String($0.dropFirst("--qa-ticklog=".count)) }
    private var lastSparkAppend: [String: Date] = [:]
    private var lastDetailAppend: Date?
    private var flushTask: Task<Void, Never>?

    // Panel UI
    @Published var isExpanded = false
    @Published var tab: NotchTab = .home
    @Published var selectedCoinId: String?
    @Published var detailSeries: [Double] = []
    @Published var detailRange: ChartRange = .d7
    @Published var isLoadingDetail = false
    @Published var searchText = ""

    // Preferences (persisted)
    @Published var currency: CryptoCurrency {
        didSet { UserDefaults.standard.set(currency.rawValue, forKey: "currency") }
    }
    @Published var refreshSeconds: Int {
        didSet {
            UserDefaults.standard.set(refreshSeconds, forKey: "refreshSeconds")
            restartTimer()
        }
    }
    @Published var watchlist: Set<String> {
        didSet { UserDefaults.standard.set(Array(watchlist), forKey: "watchlist") }
    }
    @Published var hoverToExpand: Bool {
        didSet { UserDefaults.standard.set(hoverToExpand, forKey: "hoverToExpand") }
    }
    @Published var flashOnTick: Bool {
        didSet { UserDefaults.standard.set(flashOnTick, forKey: "flashOnTick") }
    }
    @Published var appTheme: AppTheme {
        didSet { UserDefaults.standard.set(appTheme.rawValue, forKey: "appTheme") }
    }

    private var timerTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?

    var coins: [Coin] { snapshot.coins }
    var btc: Coin? { coins.first { $0.id == "bitcoin" } ?? coins.first }
    var eth: Coin? { coins.first { $0.id == "ethereum" } }

    var selectedCoin: Coin? {
        guard let id = selectedCoinId else { return nil }
        return coins.first { $0.id == id }
    }

    var filteredCoins: [Coin] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return coins }
        return coins.filter {
            $0.name.lowercased().contains(q) || $0.symbol.lowercased().contains(q)
        }
    }

    var watchlistCoins: [Coin] { coins.filter { watchlist.contains($0.id) } }

    var gainers: Int { coins.filter { ($0.priceChange24h ?? 0) > 0 }.count }
    var losers: Int { coins.filter { ($0.priceChange24h ?? 0) < 0 }.count }

    private init() {
        let savedCurrency = UserDefaults.standard.string(forKey: "currency")
            .flatMap(CryptoCurrency.init(rawValue:)) ?? .usd
        currency = savedCurrency
        let savedRefresh = UserDefaults.standard.integer(forKey: "refreshSeconds")
        refreshSeconds = savedRefresh > 0 ? savedRefresh : 60
        watchlist = Set(UserDefaults.standard.stringArray(forKey: "watchlist") ?? ["bitcoin", "ethereum", "solana"])
        hoverToExpand = UserDefaults.standard.object(forKey: "hoverToExpand") as? Bool ?? true
        flashOnTick = UserDefaults.standard.object(forKey: "flashOnTick") as? Bool ?? true
        appTheme = UserDefaults.standard.string(forKey: "appTheme")
            .flatMap(AppTheme.init(rawValue:)) ?? .dark
        snapshot = CryptoService.demoSnapshot(currency: savedCurrency)
        startTimer()
        startRealtime()
    }

    // MARK: Realtime ticks

    private func startRealtime() {
        realtime.onTick = { [weak self] coinId, priceUSD in
            guard let self else { return }
            self.tickBuffer[coinId] = priceUSD
        }
        realtime.onStatus = { [weak self] status in
            self?.realtimeStatus = status
        }
        realtime.start()

        // Flush buffered ticks to the UI ~4×/sec so per-trade floods stay smooth.
        flushTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, !Task.isCancelled else { return }
                self.applyBufferedTicks()
            }
        }

        // Instant real prices from Binance REST while the websocket warms up.
        Task { [weak self] in
            guard let self else { return }
            if let stats = await CryptoService.fetchBinanceStats(currency: self.currency) {
                self.mergeBinanceStats(stats)
            }
        }
    }

    private func applyBufferedTicks() {
        guard !tickBuffer.isEmpty else { return }
        let pending = tickBuffer
        tickBuffer.removeAll(keepingCapacity: true)
        let rate = currency.demoRate
        let now = Date()
        for (coinId, priceUSD) in pending {
            guard let idx = snapshot.coins.firstIndex(where: { $0.id == coinId }) else { continue }
            let newPrice = priceUSD * rate
            let oldPrice = snapshot.coins[idx].currentPrice
            guard newPrice > 0, abs(newPrice - oldPrice) > 0.0000001 else { continue }
            snapshot.coins[idx].currentPrice = newPrice
            tickUp[coinId] = newPrice >= oldPrice
            tickID[coinId, default: 0] += 1
            lastTickAt = now
            if let tickLogPath {
                let line = "\(now.timeIntervalSince1970) \(coinId) \(newPrice) \(newPrice >= oldPrice ? "up" : "down")\n"
                if let handle = try? FileHandle(forWritingTo: URL(fileURLWithPath: tickLogPath)) {
                    handle.seekToEndOfFile()
                    if let data = line.data(using: .utf8) { try? handle.write(contentsOf: data) }
                    try? handle.close()
                }
            }
            appendSparklinePoint(coinId: coinId, price: newPrice, now: now, throttled: true)
        }
        // Keep an open detail chart ticking too.
        if let coin = selectedCoin, let price = pending[coin.id] {
            appendDetailPoint(price: price * rate, now: now)
        }
    }

    private func appendSparklinePoint(coinId: String, price: Double, now: Date, throttled: Bool) {
        guard let idx = snapshot.coins.firstIndex(where: { $0.id == coinId }) else { return }
        if throttled, let last = lastSparkAppend[coinId], now.timeIntervalSince(last) < 1.5 { return }
        lastSparkAppend[coinId] = now
        snapshot.coins[idx].sparkline.append(price)
        if snapshot.coins[idx].sparkline.count > 240 {
            snapshot.coins[idx].sparkline.removeFirst(snapshot.coins[idx].sparkline.count - 240)
        }
    }

    private func appendDetailPoint(price: Double, now: Date) {
        guard !detailSeries.isEmpty else { return }
        if let last = lastDetailAppend, now.timeIntervalSince(last) < 1.5 { return }
        lastDetailAppend = now
        detailSeries.append(price)
        if detailSeries.count > 400 { detailSeries.removeFirst(detailSeries.count - 400) }
    }

    private func mergeBinanceStats(_ stats: [String: CryptoService.BinanceStat]) {
        for (coinId, s) in stats {
            guard let idx = snapshot.coins.firstIndex(where: { $0.id == coinId }) else { continue }
            let old = snapshot.coins[idx].currentPrice
            snapshot.coins[idx].currentPrice = s.price
            snapshot.coins[idx].priceChange24h = s.change24h
            snapshot.coins[idx].high24h = s.high
            snapshot.coins[idx].low24h = s.low
            snapshot.coins[idx].totalVolume = s.volumeUSD
            if s.price != old {
                tickUp[coinId] = s.price >= old
                tickID[coinId, default: 0] += 1
                lastTickAt = Date()
                appendSparklinePoint(coinId: coinId, price: s.price, now: Date(), throttled: false)
            }
        }
    }

    // MARK: Refresh loop

    private func startTimer() { restartTimer() }

    private func restartTimer() {
        timerTask?.cancel()
        let interval = refreshSeconds
        timerTask = Task { [weak self] in
            guard let self else { return }
            // First live refresh shortly after launch, then on the interval.
            try? await Task.sleep(nanoseconds: 600_000_000)
            while !Task.isCancelled {
                await self.refresh()
                try? await Task.sleep(nanoseconds: UInt64(interval) * 1_000_000_000)
            }
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let fresh = await CryptoService.fetchSnapshot(currency: currency)
        snapshot = fresh
        // Overlay fast Binance 24h stats so prices/% are current even if CoinGecko lagged.
        if let stats = await CryptoService.fetchBinanceStats(currency: currency) {
            mergeBinanceStats(stats)
        }
        lastRefreshError = fresh.isLive ? nil : "Showing demo data — live feed unavailable"
        // Keep the open detail chart in sync with the new price.
        if let coin = selectedCoin, detailRange == .d7, detailSeries.isEmpty {
            detailSeries = coin.sparkline
        }
    }

    func setCurrency(_ c: CryptoCurrency) {
        currency = c
        Task { await refresh() }
    }

    // MARK: Selection / detail

    func selectCoin(_ coin: Coin) {
        selectedCoinId = coin.id
        detailSeries = coin.sparkline
        detailRange = .d7
        loadDetail()
    }

    func setDetailRange(_ range: ChartRange) {
        detailRange = range
        loadDetail()
    }

    func loadDetail() {
        guard let coin = selectedCoin else { return }
        detailTask?.cancel()
        let id = coin.id
        let range = detailRange
        let cur = currency
        let fallback = coin.sparkline
        isLoadingDetail = true
        detailTask = Task { [weak self] in
            let series = await CryptoService.fetchDetailSeries(coinId: id, days: range.days, currency: cur)
            guard let self, !Task.isCancelled, self.selectedCoinId == id else { return }
            if let series, series.count >= 8 {
                self.detailSeries = series
            } else if range == .d7 {
                self.detailSeries = fallback
            }
            self.isLoadingDetail = false
        }
    }

    func closeDetail() {
        selectedCoinId = nil
        detailSeries = []
        detailTask?.cancel()
    }

    func toggleWatchlist(_ coin: Coin) {
        if watchlist.contains(coin.id) { watchlist.remove(coin.id) }
        else { watchlist.insert(coin.id) }
    }

    func expand() {
        guard !isExpanded else { return }
        isExpanded = true
    }

    func collapse() {
        guard isExpanded else { return }
        isExpanded = false
        closeDetail()
        tab = .home
        searchText = ""
    }

    func toggleExpanded() {
        isExpanded ? collapse() : expand()
    }
}
