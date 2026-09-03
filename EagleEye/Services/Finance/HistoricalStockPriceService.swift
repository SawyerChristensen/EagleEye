//
//  HistoricalStockPriceService.swift
//  EagleEye
//
//  A free, keyless source of historical daily stock closing prices, the
//  second piece (after `PTRDocumentParser`) toward computing the
//  "beats the market" metric from a member's raw disclosed transactions (see
//  `MarketPerformanceService`).
//
//  Backed by Yahoo Finance's unofficial `/v8/finance/chart/` endpoint, which
//  returns daily OHLC history as JSON with no API key or signup required —
//  matching the project's preference for keyless sources over the paid
//  services (e.g. Quiver) that otherwise offer this. (Previously backed by
//  Stooq's `/q/d/l/` CSV feed, which as of 2026-08-20 sits behind a
//  client-side JS proof-of-work challenge on every request and no longer
//  returns data to a plain HTTP client — see git history for that version.)
//
//  Resolved prices are cached on-device (`HistoricalPriceCache`) keyed by
//  ticker + requested date, since a historical closing price never changes
//  once fetched. Beyond avoiding redundant requests, this lets the
//  "beats the market" computation for one member reuse a price another
//  member's computation already fetched (many members trade the same
//  handful of tickers around the same start/end-of-year dates), and lets
//  already-cached members' figures keep computing when Yahoo is unreachable.
//

import Foundation

/// Looks up a US-listed ticker's closing price on (or just before) a given
/// date from Yahoo Finance's free daily chart feed.
struct HistoricalStockPriceService {
    var session: URLSession = NetworkingSession.shared

    enum ServiceError: LocalizedError {
        case invalidTicker
        case badResponse(Int)
        case noData

        var errorDescription: String? {
            switch self {
            case .invalidTicker:
                "Not a valid ticker symbol."
            case .badResponse(let code):
                "Yahoo Finance returned HTTP \(code)."
            case .noData:
                "No price history available for that ticker/date."
            }
        }
    }

    /// How many calendar days a lookup window reaches back from the requested
    /// date, enough to cross weekends and the longest market holiday gaps
    /// (e.g. the Christmas/New Year's stretch) in one request.
    private static let windowDays = 10

    /// Returns the closing price for `ticker` on the most recent trading day
    /// at or before `date` — markets are closed on weekends and holidays, so
    /// the requested date itself may not have traded.
    func closingPrice(forTicker ticker: String, on date: Date) async throws -> Double {
        let symbol = ticker.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !symbol.isEmpty else { throw ServiceError.invalidTicker }

        let cacheKey = Self.cacheKey(ticker: symbol, date: date)
        if let cached = HistoricalPriceCache.price(forKey: cacheKey) {
            return cached
        }

        guard let start = Self.calendar.date(byAdding: .day, value: -Self.windowDays, to: date),
              let end = Self.calendar.date(byAdding: .day, value: 1, to: date),
              let encodedSymbol = symbol.uppercased().addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            throw ServiceError.invalidTicker
        }

        var components = URLComponents(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encodedSymbol)")!
        components.queryItems = [
            URLQueryItem(name: "period1", value: String(Int(start.timeIntervalSince1970))),
            URLQueryItem(name: "period2", value: String(Int(end.timeIntervalSince1970))),
            URLQueryItem(name: "interval", value: "1d"),
        ]
        guard let url = components.url else { throw ServiceError.invalidTicker }

        var request = URLRequest(url: url)
        // Yahoo's unofficial chart endpoint 429s any request with no
        // browser-shaped User-Agent, even well under its real rate limit.
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.badResponse(-1) }
        if http.statusCode == 404 { throw ServiceError.invalidTicker }
        guard 200..<300 ~= http.statusCode else { throw ServiceError.badResponse(http.statusCode) }

        guard let closest = Self.parseChartJSON(data).filter({ $0.date <= date }).max(by: { $0.date < $1.date }) else {
            throw ServiceError.noData
        }
        HistoricalPriceCache.store(price: closest.close, forKey: cacheKey)
        return closest.close
    }

    /// A stable per-ticker/date identifier for `HistoricalPriceCache`, reusing
    /// the existing `yyyyMMdd` formatter since it's already exact-day and
    /// timezone-consistent.
    private static func cacheKey(ticker: String, date: Date) -> String {
        "\(ticker.uppercased())|\(queryDateFormatter.string(from: date))"
    }

    /// Parses Yahoo Finance's `/v8/finance/chart/` JSON payload into rows.
    /// Exposed for testing without a network fixture. Each Unix-epoch
    /// timestamp is normalized to a midnight-ET `Date` so it compares
    /// correctly against the day-granularity dates callers request prices
    /// for. Missing closes (non-trading days inside the requested window)
    /// and an absent/errored `result` (e.g. an unknown ticker) are skipped.
    static func parseChartJSON(_ data: Data) -> [(date: Date, close: Double)] {
        guard let envelope = try? JSONDecoder().decode(ChartEnvelope.self, from: data),
              let result = envelope.chart.result?.first,
              let timestamps = result.timestamp,
              let closes = result.indicators.quote.first?.close,
              timestamps.count == closes.count else {
            return []
        }
        return zip(timestamps, closes).compactMap { timestamp, close in
            guard let close else { return nil }
            let instant = Date(timeIntervalSince1970: TimeInterval(timestamp))
            let dayComponents = calendar.dateComponents([.year, .month, .day], from: instant)
            guard let normalizedDate = calendar.date(from: dayComponents) else { return nil }
            return (normalizedDate, close)
        }
    }

    private struct ChartEnvelope: Decodable {
        let chart: Chart
    }

    private struct Chart: Decodable {
        let result: [ChartResult]?
    }

    private struct ChartResult: Decodable {
        let timestamp: [Int]?
        let indicators: Indicators
    }

    private struct Indicators: Decodable {
        let quote: [Quote]
    }

    private struct Quote: Decodable {
        let close: [Double?]
    }

    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    private static let queryDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyyMMdd"
        return formatter
    }()
}

/// On-device cache of resolved closing prices, keyed by ticker + requested
/// date, so `HistoricalStockPriceService` doesn't re-fetch a price that
/// never changes and so members whose portfolios share a ticker can compute
/// even when Yahoo can't be reached, as long as that ticker/date pair has
/// been resolved before.
private enum HistoricalPriceCache {
    private static let key = "historicalStockPriceCache"

    static func price(forKey cacheKey: String) -> Double? {
        load()[cacheKey]
    }

    static func store(price: Double, forKey cacheKey: String) {
        var entries = load()
        entries[cacheKey] = price
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load() -> [String: Double] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: Double].self, from: data) else {
            return [:]
        }
        return decoded
    }
}
