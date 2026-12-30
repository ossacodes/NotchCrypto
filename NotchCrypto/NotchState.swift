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

/// Which of the two featured "main coin" slots (either side of the notch
/// camera in the collapsed strip / menu-bar popover) is being chosen.
enum MainSlot {
    case left, right
    var other: MainSlot { self == .left ? .right : .left }
    var title: String { self == .left ? "left" : "right" }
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
    @Published var searchText = "" {
        didSet { scheduleRemoteSearch() }
    }

    // Remote search results: every CoinGecko-listed coin beyond the loaded
    // top-250 universe, fetched live as the user types (debounced).
    @Published var remoteCoins: [Coin] = []
    @Published var isSearchingRemote = false
    private var searchTask: Task<Void, Never>?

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
    /// Featured coins shown in the collapsed notch strip and menu-bar
    /// popover (left/right of the camera). Defaults: BTC / ETH.
    @Published var mainLeftId: String {
        didSet { UserDefaults.standard.set(mainLeftId, forKey: "mainLeftCoinId") }
    }
    @Published var mainRightId: String {
        didSet { UserDefaults.standard.set(mainRightId, forKey: "mainRightCoinId") }
    }
    /// Non-nil while the user is picking a main coin in Markets
    /// (Settings → Main Coins → Browse all coins…).
    @Published var pickingMainSlot: MainSlot?

    private var timerTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?

    var coins: [Coin] { snapshot.coins }
    var btc: Coin? { coins.first { $0.id == "bitcoin" } ?? coins.first }
    var eth: Coin? { coins.first { $0.id == "ethereum" } }

    /// The featured left coin (falls back to BTC/first coin if the chosen
    /// coin is delisted or not loaded yet).
    var mainLeft: Coin? { coins.first { $0.id == mainLeftId } ?? btc }
    /// The featured right coin (falls back to ETH).
    var mainRight: Coin? { coins.first { $0.id == mainRightId } ?? eth ?? coins.dropFirst().first }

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

    /// What the lists show while searching: local matches first (market-cap
    /// order), then live remote hits for coins beyond the loaded universe —
    /// so every listed coin can be found, not just the top 250.
    var displayCoins: [Coin] {
        let local = filteredCoins
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return local }
        let shownIds = Set(local.map(\.id))
        let loadedIds = Set(coins.map(\.id))
        let extra = remoteCoins.filter { !shownIds.contains($0.id) && !loadedIds.contains($0.id) }
        return local + extra
    }

    private func scheduleRemoteSearch() {
        searchTask?.cancel()
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else {
            remoteCoins = []
            isSearchingRemote = false
            return
        }
        isSearchingRemote = true
        let currency = self.currency
        searchTask = Task { [weak self] in
            // Debounce: wait for typing to settle, then hit the live search API.
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, !Task.isCancelled else { return }
            let results = await CryptoService.searchCoins(query: query, currency: currency)
            guard !Task.isCancelled,
                  self.searchText.trimmingCharacters(in: .whitespaces) == query else { return }
            let loadedIds = Set(self.coins.map(\.id))
            self.remoteCoins = results.filter { !loadedIds.contains($0.id) }
            self.isSearchingRemote = false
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
        mainLeftId = UserDefaults.standard.string(forKey: "mainLeftCoinId") ?? "bitcoin"
        mainRightId = UserDefaults.standard.string(forKey: "mainRightCoinId") ?? "ethereum"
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
        var merged = fresh
        // Preserve coins brought in via search (beyond the loaded top 250) so
        // an open detail page or a pinned watchlist entry survives a sync.
        let freshIds = Set(fresh.coins.map(\.id))
        merged.coins.append(contentsOf: snapshot.coins.filter { !freshIds.contains($0.id) })
        snapshot = merged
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
        // While picking a main coin in Markets, a tap assigns instead of opening.
        if let slot = pickingMainSlot {
            assignMainCoin(slot, coin, fromPicker: true)
            return
        }
        // Searched coins live outside the loaded universe until opened:
        // adopt them into the snapshot so detail lookups/realtime work.
        if !snapshot.coins.contains(where: { $0.id == coin.id }) {
            snapshot.coins.append(coin)
        }
        selectedCoinId = coin.id
        detailSeries = coin.sparkline
        detailRange = .d7
        loadDetail()
        // Light stub (search enrichment failed): fetch its full row now.
        if coin.currentPrice == 0 || coin.sparkline.isEmpty {
            let id = coin.id
            let cur = currency
            Task { [weak self] in
                guard let self,
                      let fresh = await CryptoService.fetchCoinsByIds([id], currency: cur)?.first else { return }
                if let idx = self.snapshot.coins.firstIndex(where: { $0.id == id }) {
                    self.snapshot.coins[idx] = fresh
                }
                if self.selectedCoinId == id && self.detailSeries.isEmpty {
                    self.detailSeries = fresh.sparkline
                }
            }
        }
    }

    // MARK: Main coins (featured left/right trackers)

    private func mainId(for slot: MainSlot) -> String {
        slot == .left ? mainLeftId : mainRightId
    }

    private func setMainId(_ slot: MainSlot, _ id: String) {
        if slot == .left { mainLeftId = id } else { mainRightId = id }
    }

    /// Assign a coin to a main slot. Picking the coin currently in the other
    /// slot swaps the two, so the featured pair always stays distinct.
    /// `fromPicker` = chosen in Markets browse mode: adopt the coin, end the
    /// pick session and return to Settings.
    func assignMainCoin(_ slot: MainSlot, _ coin: Coin, fromPicker: Bool = false) {
        if !snapshot.coins.contains(where: { $0.id == coin.id }) {
            snapshot.coins.append(coin)
        }
        if coin.id == mainId(for: slot.other) {
            setMainId(slot.other, mainId(for: slot))
        }
        setMainId(slot, coin.id)
        if fromPicker {
            pickingMainSlot = nil
            tab = .settings
        }
    }

    func beginPickingMainCoin(_ slot: MainSlot) {
        pickingMainSlot = slot
        closeDetail()
        tab = .markets
    }

    func cancelPickingMainCoin() {
        pickingMainSlot = nil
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
        pickingMainSlot = nil
        tab = .home
        searchText = ""
    }

    func toggleExpanded() {
        isExpanded ? collapse() : expand()
    }
}
