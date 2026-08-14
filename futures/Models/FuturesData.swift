import Foundation

// MARK: - Yahoo Finance Chart API Response Models
struct YahooChartResponse: Codable {
    let chart: Chart
}

struct Chart: Codable {
    let result: [ChartResult]
}

struct ChartResult: Codable {
    let meta: ChartMeta?
}

struct ChartMeta: Codable {
    let regularMarketPrice: Double
    let chartPreviousClose: Double

    enum CodingKeys: String, CodingKey {
        case regularMarketPrice
        case chartPreviousClose
    }
}

// MARK: - App Data Models
struct FuturesData {
    let symbol: String
    let displayName: String
    let price: Double
    let change: Double
    let changePercent: Double

    var formattedPrice: String {
        String(format: "%.2f", price)
    }

    var formattedChange: String {
        let prefix = change >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.2f", change))"
    }

    var formattedChangePercent: String {
        let prefix = changePercent >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.2f", changePercent))%"
    }
}

enum FuturesTicker: String, CaseIterable {
    case sp500 = "ES=F"
    case nasdaq = "NQ=F"
    case usdkrw = "KRW=X"

    var displayName: String {
        switch self {
        case .sp500: return "S&P 500"
        case .nasdaq: return "NASDAQ"
        case .usdkrw: return "USD/KRW"
        }
    }
}
