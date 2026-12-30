import Foundation

enum RealtimeStatus: Equatable {
    case connecting
    case live(source: String)
    case reconnecting
    case stopped

    var label: String {
        switch self {
        case .connecting: return "Connecting…"
        case .live(let s): return "Live · \(s)"
        case .reconnecting: return "Reconnecting…"
        case .stopped: return "Polling only"
        }
    }
    var isLive: Bool {
        if case .live = self { return true }
        return false
    }
}

/// Real-time price feed over websockets.
/// Primary: Binance combined trade streams (per-trade ticks, coverage of all tracked coins).
/// Fallback: Coinbase Exchange ticker channel (major coins), if Binance is unreachable.
@MainActor
final class RealtimeService {
    var onTick: ((String, Double) -> Void)?   // coinId, price in USD
    var onStatus: ((RealtimeStatus) -> Void)?

    private var loopTask: Task<Void, Never>?
    private var generation = 0

    private static let binanceSymbols: [String: String] = [
        "bitcoin": "btcusdt",
        "ethereum": "ethusdt",
        "usd-coin": "usdcusdt",
        "binancecoin": "bnbusdt",
        "solana": "solusdt",
        "ripple": "xrpusdt",
        "cardano": "adausdt",
        "dogecoin": "dogeusdt",
        "tron": "trxusdt",
    ]

    private static let coinbaseProducts: [String: String] = [
        "bitcoin": "BTC-USD",
        "ethereum": "ETH-USD",
        "solana": "SOL-USD",
        "ripple": "XRP-USD",
        "cardano": "ADA-USD",
        "dogecoin": "DOGE-USD",
    ]

    func start() {
        guard loopTask == nil else { return }
        loopTask = Task { [weak self] in
            guard let self else { return }
            await self.supervise()
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
        generation += 1
        onStatus?(.stopped)
    }

    private func supervise() async {
        var attempt = 0
        var useCoinbase = false
        while !Task.isCancelled {
            attempt += 1
            let gen = generation
            _ = gen
            onStatus?(attempt == 1 ? .connecting : .reconnecting)

            let started = Date()
            let gotTicks = await connectOnce(useCoinbase: useCoinbase)
            let lasted = Date().timeIntervalSince(started)

            if gotTicks, lasted > 45 {
                attempt = 0 // healthy long-lived connection: reset backoff
            }
            if !gotTicks {
                useCoinbase.toggle() // primary unreachable: try the other feed next round
            } else if attempt.isMultiple(of: 4) {
                useCoinbase.toggle()
            }
            if Task.isCancelled { break }
            let backoff = min(30.0, pow(2.0, Double(min(attempt, 5))))
            try? await Task.sleep(nanoseconds: UInt64(backoff * 1_000_000_000))
        }
    }

    /// Returns true if at least one tick was received during this connection.
    private func connectOnce(useCoinbase: Bool) async -> Bool {
        generation += 1
        let gen = generation
        let urlString: String
        if useCoinbase {
            urlString = "wss://ws-feed.exchange.coinbase.com"
        } else {
            let streams = Self.binanceSymbols.values.map { "\($0)@trade" }.joined(separator: "/")
            urlString = "wss://stream.binance.com:9443/stream?streams=\(streams)"
        }
        guard let url = URL(string: urlString) else { return false }
        let task = URLSession.shared.webSocketTask(with: url)
        task.resume()

        // Periodic ping so the socket survives idle periods / proxies.
        let pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                guard let self, self.generation == gen, !Task.isCancelled else { return }
                task.sendPing { _ in }
            }
        }
        defer { pingTask.cancel(); task.cancel(with: .normalClosure, reason: nil) }

        // Coinbase must subscribe explicitly.
        if useCoinbase {
            let products = Array(Self.coinbaseProducts.values)
            let sub = "{\"type\":\"subscribe\",\"channels\":[{\"name\":\"ticker\",\"product_ids\":[\""
                + products.joined(separator: "\",\"") + "\"]}]}"
            try? await task.send(.string(sub))
        }

        var gotTicks = false
        var announcedLive = false
        do {
            while !Task.isCancelled {
                let message = try await task.receive()
                let text: String
                switch message {
                case .string(let s): text = s
                case .data(let d): text = String(data: d, encoding: .utf8) ?? ""
                @unknown default: continue
                }
                guard let tick = Self.parse(text, coinbase: useCoinbase) else { continue }
                if !announcedLive {
                    announcedLive = true
                    onStatus?(.live(source: useCoinbase ? "Coinbase" : "Binance"))
                }
                gotTicks = true
                onTick?(tick.coinId, tick.priceUSD)
            }
        } catch {
            // Socket closed / network error: supervisor will retry with backoff.
        }
        return gotTicks
    }

    private struct ParsedTick { let coinId: String; let priceUSD: Double }

    private static func parse(_ text: String, coinbase: Bool) -> ParsedTick? {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        if coinbase {
            guard (obj["type"] as? String) == "ticker",
                  let product = obj["product_id"] as? String,
                  let priceStr = obj["price"] as? String,
                  let price = Double(priceStr),
                  let coinId = coinbaseProducts.first(where: { $0.value == product })?.key
            else { return nil }
            return ParsedTick(coinId: coinId, priceUSD: price)
        }

        // Binance combined stream: {"stream":"btcusdt@trade","data":{"s":"BTCUSDT","p":"47877.95"}}
        guard let payload = obj["data"] as? [String: Any],
              let symbol = payload["s"] as? String,
              let priceStr = payload["p"] as? String,
              let price = Double(priceStr),
              let coinId = binanceSymbols.first(where: { $0.value == symbol.lowercased() })?.key
        else { return nil }
        return ParsedTick(coinId: coinId, priceUSD: price)
    }
}
