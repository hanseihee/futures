import Foundation
import Combine

class FuturesService: ObservableObject {
    @Published var sp500Data: FuturesData?
    @Published var nasdaqData: FuturesData?
    @Published var usdkrwData: FuturesData?
    @Published var isLoading = false
    @Published var errorMessage: String?

    func fetchFuturesData() async {
        await MainActor.run { isLoading = true }

        // Yahoo Finance v8 chart API 사용 (인증 불필요)
        let symbols = [FuturesTicker.sp500.rawValue, FuturesTicker.nasdaq.rawValue, FuturesTicker.usdkrw.rawValue]

        for ticker in symbols {
            await fetchSingleFuture(ticker: ticker)
        }

        await MainActor.run {
            isLoading = false
        }
    }

    private func fetchSingleFuture(ticker: String) async {
        let urlString = "https://query1.finance.yahoo.com/v8/finance/chart/\(ticker)"

        guard let url = URL(string: urlString) else {
            print("❌ Invalid URL for \(ticker)")
            return
        }

        print("📡 Fetching \(ticker) from: \(url)")

        do {
            let (data, response) = try await URLSession.shared.data(from: url)

            if let httpResponse = response as? HTTPURLResponse {
                print("📊 HTTP Status for \(ticker): \(httpResponse.statusCode)")
            }

            // Debug: print raw JSON
            if let jsonString = String(data: data, encoding: .utf8) {
                print("📄 Raw JSON for \(ticker): \(jsonString.prefix(300))...")
            }

            let decodedResponse = try JSONDecoder().decode(YahooChartResponse.self, from: data)

            guard let result = decodedResponse.chart.result.first,
                  let meta = result.meta else {
                print("❌ No data in response for \(ticker)")
                return
            }

            let price = meta.regularMarketPrice
            let previousClose = meta.chartPreviousClose
            let change = price - previousClose
            let changePercent = (change / previousClose) * 100

            let displayName: String
            switch ticker {
            case FuturesTicker.sp500.rawValue:
                displayName = FuturesTicker.sp500.displayName
            case FuturesTicker.nasdaq.rawValue:
                displayName = FuturesTicker.nasdaq.displayName
            case FuturesTicker.usdkrw.rawValue:
                displayName = FuturesTicker.usdkrw.displayName
            default:
                displayName = ticker
            }

            let futuresData = FuturesData(
                symbol: ticker,
                displayName: displayName,
                price: price,
                change: change,
                changePercent: changePercent
            )

            await MainActor.run {
                if ticker == FuturesTicker.sp500.rawValue {
                    sp500Data = futuresData
                } else if ticker == FuturesTicker.nasdaq.rawValue {
                    nasdaqData = futuresData
                } else if ticker == FuturesTicker.usdkrw.rawValue {
                    usdkrwData = futuresData
                }
                print("✅ Updated \(ticker): \(futuresData.formattedPrice)")
            }

        } catch {
            print("❌ Error fetching \(ticker): \(error)")
        }
    }

}
