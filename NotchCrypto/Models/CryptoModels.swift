import Foundation
import SwiftUI

// MARK: - Currency

enum CryptoCurrency: String, CaseIterable, Identifiable {
    case usd = "USD"
    case eur = "EUR"
    case gbp = "GBP"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .usd: return "$"
        case .eur: return "€"
        case .gbp: return "£"
        }
    }
    /// Used only to convert the offline demo snapshot.
    var demoRate: Double {
        switch self {
        case .usd: return 1.0
        case .eur: return 0.92
        case .gbp: return 0.79
        }
    }
    var code: String { rawValue.lowercased() }
}

// MARK: - Coin

struct Coin: Identifiable, Codable, Hashable {
    let id: String
    let symbol: String
    let name: String
    var currentPrice: Double
    var marketCap: Double?
    var totalVolume: Double?
    var priceChange24h: Double?
    var priceChange7d: Double?
    var sparkline: [Double]
    var ath: Double?
    var circulatingSupply: Double?
    var high24h: Double?
    var low24h: Double?
    var rank: Int?

    var upperSymbol: String { symbol.uppercased() }

    /// Brand-ish accent colour per coin.
    var accent: Color {
        switch id {
        case "bitcoin": return Color(red: 0.973, green: 0.576, blue: 0.102)
        case "ethereum": return Color(red: 0.490, green: 0.545, blue: 0.945)
        case "tether": return Color(red: 0.153, green: 0.682, blue: 0.502)
        case "binancecoin": return Color(red: 0.945, green: 0.780, blue: 0.106)
        case "solana": return Color(red: 0.580, green: 0.360, blue: 0.965)
        case "ripple": return Color(red: 0.450, green: 0.510, blue: 0.580)
        case "usd-coin": return Color(red: 0.160, green: 0.430, blue: 0.820)
        case "cardano": return Color(red: 0.160, green: 0.420, blue: 0.880)
        case "dogecoin": return Color(red: 0.790, green: 0.660, blue: 0.330)
        case "tron": return Color(red: 0.920, green: 0.180, blue: 0.200)
        default: return Color(red: 0.400, green: 0.640, blue: 0.980)
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, symbol, name
        case currentPrice = "current_price"
        case marketCap = "market_cap"
        case totalVolume = "total_volume"
        case priceChange24h = "price_change_percentage_24h"
        case priceChange7d = "price_change_percentage_7d_in_currency"
        case sparklineIn7d = "sparkline_in_7d"
        case ath
        case circulatingSupply = "circulating_supply"
        case high24h = "high_24h"
        case low24h = "low_24h"
        case rank = "market_cap_rank"
    }

    private struct SparklineContainer: Codable { var price: [Double]? }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        symbol = try c.decode(String.self, forKey: .symbol)
        name = try c.decode(String.self, forKey: .name)
        currentPrice = try c.decodeIfPresent(Double.self, forKey: .currentPrice) ?? 0
        marketCap = try c.decodeIfPresent(Double.self, forKey: .marketCap)
        totalVolume = try c.decodeIfPresent(Double.self, forKey: .totalVolume)
        priceChange24h = try c.decodeIfPresent(Double.self, forKey: .priceChange24h)
        priceChange7d = try c.decodeIfPresent(Double.self, forKey: .priceChange7d)
        sparkline = (try? c.decode(SparklineContainer.self, forKey: .sparklineIn7d).price) ?? []
        ath = try c.decodeIfPresent(Double.self, forKey: .ath)
        circulatingSupply = try c.decodeIfPresent(Double.self, forKey: .circulatingSupply)
        high24h = try c.decodeIfPresent(Double.self, forKey: .high24h)
        low24h = try c.decodeIfPresent(Double.self, forKey: .low24h)
        rank = try c.decodeIfPresent(Int.self, forKey: .rank)
    }

    init(id: String, symbol: String, name: String, currentPrice: Double,
         marketCap: Double? = nil, totalVolume: Double? = nil,
         priceChange24h: Double? = nil, priceChange7d: Double? = nil,
         sparkline: [Double] = [], ath: Double? = nil,
         circulatingSupply: Double? = nil, high24h: Double? = nil,
         low24h: Double? = nil, rank: Int? = nil) {
        self.id = id; self.symbol = symbol; self.name = name
        self.currentPrice = currentPrice; self.marketCap = marketCap
        self.totalVolume = totalVolume; self.priceChange24h = priceChange24h
        self.priceChange7d = priceChange7d; self.sparkline = sparkline
        self.ath = ath; self.circulatingSupply = circulatingSupply
        self.high24h = high24h; self.low24h = low24h; self.rank = rank
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(symbol, forKey: .symbol); try c.encode(name, forKey: .name)
        try c.encode(currentPrice, forKey: .currentPrice)
        try c.encodeIfPresent(marketCap, forKey: .marketCap)
        try c.encodeIfPresent(totalVolume, forKey: .totalVolume)
        try c.encodeIfPresent(priceChange24h, forKey: .priceChange24h)
        try c.encodeIfPresent(priceChange7d, forKey: .priceChange7d)
        try c.encode(SparklineContainer(price: sparkline), forKey: .sparklineIn7d)
        try c.encodeIfPresent(ath, forKey: .ath)
        try c.encodeIfPresent(circulatingSupply, forKey: .circulatingSupply)
        try c.encodeIfPresent(high24h, forKey: .high24h)
        try c.encodeIfPresent(low24h, forKey: .low24h)
        try c.encodeIfPresent(rank, forKey: .rank)
    }
}

// MARK: - Global market

struct GlobalMarket: Codable {
    var totalMarketCapUSD: Double = 0
    var totalVolumeUSD: Double = 0
    var btcDominance: Double = 0
    var ethDominance: Double = 0
    var marketChange24h: Double = 0
    var activeCryptos: Int = 0

    private struct Resp: Codable { let data: DataBlock }
    private struct DataBlock: Codable {
        let total_market_cap: [String: Double]?
        let total_volume: [String: Double]?
        let market_cap_percentage: [String: Double]?
        let market_change_percentage_24h_usd: Double?
        let active_cryptocurrencies: Int?
    }

    static func decode(from data: Data) throws -> GlobalMarket {
        let r = try JSONDecoder().decode(Resp.self, from: data)
        return GlobalMarket(
            totalMarketCapUSD: r.data.total_market_cap?["usd"] ?? 0,
            totalVolumeUSD: r.data.total_volume?["usd"] ?? 0,
            btcDominance: r.data.market_cap_percentage?["btc"] ?? 0,
            ethDominance: r.data.market_cap_percentage?["eth"] ?? 0,
            marketChange24h: r.data.market_change_percentage_24h_usd ?? 0,
            activeCryptos: r.data.active_cryptocurrencies ?? 0)
    }
}

// MARK: - Fear & Greed

struct FearGreed: Codable {
    var value: Int
    var classification: String

    var label: String {
        switch value {
        case 0...24: return "Extreme Fear"
        case 25...46: return "Fear"
        case 47...54: return "Neutral"
        case 55...74: return "Greed"
        default: return "Extreme Greed"
        }
    }
    var shortLabel: String {
        switch value {
        case 0...24: return "Ext. Fear"
        case 25...46: return "Fear"
        case 47...54: return "Neutral"
        case 55...74: return "Greed"
        default: return "Ext. Greed"
        }
    }
    var color: Color {
        switch value {
        case 0...24: return DS.red
        case 25...46: return Color(red: 0.950, green: 0.550, blue: 0.280)
        case 47...54: return DS.yellow
        case 55...74: return Color(red: 0.400, green: 0.830, blue: 0.420)
        default: return DS.green
        }
    }

    private struct Resp: Codable { let data: [Entry] }
    private struct Entry: Codable { let value: String; let value_classification: String }

    static func decode(from data: Data) throws -> FearGreed {
        let r = try JSONDecoder().decode(Resp.self, from: data)
        guard let first = r.data.first, let v = Int(first.value) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "bad fng"))
        }
        return FearGreed(value: v, classification: first.value_classification)
    }
}

// MARK: - Market snapshot

struct MarketSnapshot {
    var coins: [Coin]
    var global: GlobalMarket
    var fearGreed: FearGreed
    var isLive: Bool
    var updatedAt: Date
}
