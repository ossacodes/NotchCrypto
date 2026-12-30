import Foundation

enum CryptoService {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 9
        c.timeoutIntervalForResource = 12
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    private static func get(_ urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        return try await get(url)
    }

    private static func get(_ url: URL) async throws -> Data {
        var req = URLRequest(url: url)
        req.setValue("NotchCrypto/1.0 macOS", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return data
    }

    // MARK: Live fetch (each source independent so one failure can't blank the panel)

    static func fetchSnapshot(currency: CryptoCurrency) async -> MarketSnapshot {
        async let coinsTask = fetchCoins(currency: currency)
        async let globalTask = fetchGlobal()
        async let fngTask = fetchFearGreed()

        let coins = await coinsTask
        let global = await globalTask
        let fng = await fngTask

        if let coins, !coins.isEmpty {
            return MarketSnapshot(
                coins: coins,
                global: global ?? .demo,
                fearGreed: fng ?? .demo,
                isLive: true,
                updatedAt: Date())
        }
        // CoinGecko is rate-limited / offline -> realistic demo snapshot.
        var demo = MarketSnapshot.demo(currency: currency)
        if let global { demo.global = global }
        if let fng { demo.fearGreed = fng }
        demo.updatedAt = Date()
        return demo
    }

    static func fetchCoins(currency: CryptoCurrency) async -> [Coin]? {
        let url = "https://api.coingecko.com/api/v3/coins/markets?vs_currency=\(currency.code)"
            + "&order=market_cap_desc&per_page=250&page=1&sparkline=true"
            + "&price_change_percentage=24h,7d&locale=en"
        do {
            let data = try await get(url)
            var coins = try JSONDecoder().decode([Coin].self, from: data)
            for i in coins.indices where coins[i].rank == nil { coins[i].rank = i + 1 }
            return coins
        } catch {
            return nil
        }
    }

    static func fetchGlobal() async -> GlobalMarket? {
        do {
            let data = try await get("https://api.coingecko.com/api/v3/global")
            return try GlobalMarket.decode(from: data)
        } catch { return nil }
    }

    static func fetchFearGreed() async -> FearGreed? {
        do {
            let data = try await get("https://api.alternative.me/fng/?limit=1")
            return try FearGreed.decode(from: data)
        } catch { return nil }
    }

    // MARK: Binance 24h stats (fast REST overlay between full syncs)

    struct BinanceStat {
        var price: Double
        var change24h: Double
        var high: Double
        var low: Double
        var volumeUSD: Double
    }

    private static let binanceCoinMap: [String: String] = [
        "BTCUSDT": "bitcoin", "ETHUSDT": "ethereum", "BNBUSDT": "binancecoin",
        "SOLUSDT": "solana", "XRPUSDT": "ripple", "USDCUSDT": "usd-coin",
        "ADAUSDT": "cardano", "DOGEUSDT": "dogecoin", "TRXUSDT": "tron",
    ]

    static func fetchBinanceStats(currency: CryptoCurrency) async -> [String: BinanceStat]? {
        let symbols = binanceCoinMap.keys.sorted()
        let json = symbols.map { "\"\($0)\"" }.joined(separator: ",")
        let encoded = json.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? json
        guard let url = URL(string: "https://api.binance.com/api/v3/ticker/24hr?symbols=[\(encoded)]") else { return nil }
        do {
            let (data, _) = try await session.data(from: url)
            struct Row: Codable {
                let symbol: String
                let lastPrice: String
                let priceChangePercent: String
                let highPrice: String
                let lowPrice: String
                let quoteVolume: String
                enum CodingKeys: String, CodingKey {
                    case symbol, lastPrice, priceChangePercent, highPrice, lowPrice, quoteVolume
                }
            }
            let rows = try JSONDecoder().decode([Row].self, from: data)
            let rate = currency.demoRate
            var out: [String: BinanceStat] = [:]
            for r in rows {
                guard let coinId = binanceCoinMap[r.symbol] else { continue }
                out[coinId] = BinanceStat(
                    price: (Double(r.lastPrice) ?? 0) * rate,
                    change24h: Double(r.priceChangePercent) ?? 0,
                    high: (Double(r.highPrice) ?? 0) * rate,
                    low: (Double(r.lowPrice) ?? 0) * rate,
                    volumeUSD: (Double(r.quoteVolume) ?? 0) * rate)
            }
            return out.isEmpty ? nil : out
        } catch {
            return nil
        }
    }

    static func fetchDetailSeries(coinId: String, days: Int, currency: CryptoCurrency) async -> [Double]? {
        let url = "https://api.coingecko.com/api/v3/coins/\(coinId)/market_chart?vs_currency=\(currency.code)&days=\(days)"
        do {
            let data = try await get(url)
            struct Resp: Codable { let prices: [[Double]] }
            let r = try JSONDecoder().decode(Resp.self, from: data)
            let prices = r.prices.map(\.last).compactMap { $0 }
            // CoinGecko returns ~1000 points for 1Y; thin it for smooth rendering.
            if prices.count > 220 {
                let step = prices.count / 220
                return prices.enumerated().filter { $0.offset % step == 0 }.map(\.element)
            }
            return prices.isEmpty ? nil : prices
        } catch {
            return nil
        }
    }

    // MARK: Search — every CoinGecko-listed coin, not just the loaded top 250

    private struct SearchResponse: Codable {
        struct Hit: Codable {
            let id: String
            let name: String
            let symbol: String
            let rank: Int?
            enum CodingKeys: String, CodingKey {
                case id, name, symbol
                case rank = "market_cap_rank"
            }
        }
        let coins: [Hit]
    }

    /// Full market rows for specific coin ids (price, sparkline, % changes…).
    static func fetchCoinsByIds(_ ids: [String], currency: CryptoCurrency) async -> [Coin]? {
        guard !ids.isEmpty else { return nil }
        var comps = URLComponents(string: "https://api.coingecko.com/api/v3/coins/markets")
        comps?.queryItems = [
            URLQueryItem(name: "vs_currency", value: currency.code),
            URLQueryItem(name: "ids", value: ids.joined(separator: ",")),
            URLQueryItem(name: "order", value: "market_cap_desc"),
            URLQueryItem(name: "sparkline", value: "true"),
            URLQueryItem(name: "price_change_percentage", value: "24h,7d"),
            URLQueryItem(name: "locale", value: "en"),
        ]
        guard let url = comps?.url else { return nil }
        do {
            let data = try await get(url)
            return try JSONDecoder().decode([Coin].self, from: data)
        } catch {
            return nil
        }
    }

    /// Live search across all CoinGecko listings. Top hits are enriched with
    /// market data so they render and open exactly like loaded coins; if the
    /// enrichment call fails, light stubs are returned (selecting one fetches
    /// its full row on demand — see NotchState.selectCoin).
    static func searchCoins(query: String, currency: CryptoCurrency) async -> [Coin] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var comps = URLComponents(string: "https://api.coingecko.com/api/v3/search")
        comps?.queryItems = [URLQueryItem(name: "query", value: q)]
        guard let url = comps?.url else { return [] }
        let hits: [SearchResponse.Hit]
        do {
            let data = try await get(url)
            hits = Array(try JSONDecoder().decode(SearchResponse.self, from: data).coins.prefix(15))
        } catch {
            return []
        }
        guard !hits.isEmpty else { return [] }

        if let enriched = await fetchCoinsByIds(hits.map(\.id), currency: currency), !enriched.isEmpty {
            // Restore search-relevance order (markets call sorts by market cap).
            let order = Dictionary(uniqueKeysWithValues: hits.enumerated().map { ($1.id, $0) })
            return enriched.sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
        }
        return hits.map { hit in
            Coin(id: hit.id, symbol: hit.symbol.lowercased(), name: hit.name,
                 currentPrice: 0, sparkline: [], rank: hit.rank)
        }
    }

    // MARK: Demo snapshot (deterministic, also the instant first paint)

    static func demoSnapshot(currency: CryptoCurrency) -> MarketSnapshot {
        MarketSnapshot.demo(currency: currency)
    }

    static func series(seedText: String, points: Int, start: Double, end: Double, volatility: Double = 0.022) -> [Double] {
        // Stable LCG random walk from seedText -> end, so sparklines look organic but repeatable.
        var seed: UInt64 = 1469598103934665603
        for b in seedText.utf8 { seed = (seed ^ UInt64(b)) &* 1099511628211 }
        func rand() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0xFFFF) / 32768.0 - 1.0 // -1...1
        }
        var out: [Double] = []
        var driftStep = 0.0
        var value = start
        let total = Double(points - 1)
        for i in 0..<points {
            let t = Double(i) / total
            let anchor = start + (end - start) * t
            driftStep += rand() * volatility * 0.6
            driftStep *= 0.92
            value = anchor + driftStep * end * 0.35 + rand() * volatility * end * 0.10 * (1.0 - abs(t - 0.5))
            if i == points - 1 { value = end }
            if i == 0 { value = start }
            out.append(max(value, end * 0.01))
        }
        return out
    }
}

extension MarketSnapshot {
    static func demo(currency: CryptoCurrency) -> MarketSnapshot {
        let rate = currency.demoRate
        func c(_ id: String, _ sym: String, _ name: String, _ usdPrice: Double,
               _ capB: Double, _ volB: Double, _ ch24: Double, _ ch7: Double, _ athUSD: Double,
               _ supplyM: Double, _ rank: Int) -> Coin {
            let price = usdPrice * rate
            let start7 = price / (1 + ch7 / 100)
            let spark = CryptoService.series(seedText: id, points: 42, start: start7, end: price)
            let hi = price * (1 + abs(ch24) / 220)
            let lo = price * (1 - abs(ch24) / 180)
            return Coin(id: id, symbol: sym, name: name, currentPrice: price,
                        marketCap: capB * 1e9 * rate, totalVolume: volB * 1e9 * rate,
                        priceChange24h: ch24, priceChange7d: ch7, sparkline: spark,
                        ath: athUSD * rate, circulatingSupply: supplyM * 1e6,
                        high24h: hi, low24h: lo, rank: rank)
        }

        let coins: [Coin] = [
            c("bitcoin", "btc", "Bitcoin", 97482, 1920, 38.4, 2.41, 6.18, 126080, 19.84, 1),
            c("ethereum", "eth", "Ethereum", 3421.6, 412, 14.2, 3.86, 9.42, 4956, 120.4, 2),
            c("tether", "usdt", "Tether", 1.0002, 186, 52.8, 0.02, -0.01, 1.32, 186000, 3),
            c("binancecoin", "bnb", "BNB", 692.4, 99.6, 1.9, 1.24, 2.8, 1370, 144, 4),
            c("solana", "sol", "Solana", 214.8, 104, 3.6, 5.72, 12.4, 294, 484, 5),
            c("ripple", "xrp", "XRP", 2.41, 139, 2.8, -1.84, 4.1, 3.65, 57700, 6),
            c("usd-coin", "usdc", "USD Coin", 0.9998, 41.2, 7.4, 0.01, 0.0, 1.17, 41200, 7),
            c("cardano", "ada", "Cardano", 0.984, 35.1, 0.54, 4.36, 7.9, 3.09, 35700, 8),
            c("dogecoin", "doge", "Dogecoin", 0.412, 61.0, 2.1, 8.92, 18.6, 0.731, 148000, 9),
            c("tron", "trx", "TRON", 0.268, 23.1, 0.41, 0.84, 1.6, 0.431, 86200, 10),
        ]

        let global = GlobalMarket(
            totalMarketCapUSD: 3.24e12 * rate,
            totalVolumeUSD: 142e9 * rate,
            btcDominance: 57.4,
            ethDominance: 12.9,
            marketChange24h: 1.86,
            activeCryptos: 20884)

        return MarketSnapshot(coins: coins, global: global,
                              fearGreed: FearGreed(value: 72, classification: "Greed"),
                              isLive: false, updatedAt: Date())
    }
}

extension GlobalMarket {
    static var demo: GlobalMarket {
        GlobalMarket(totalMarketCapUSD: 3.24e12, totalVolumeUSD: 142e9,
                     btcDominance: 57.4, ethDominance: 12.9,
                     marketChange24h: 1.86, activeCryptos: 20884)
    }
}

extension FearGreed {
    static var demo: FearGreed { FearGreed(value: 72, classification: "Greed") }
}
