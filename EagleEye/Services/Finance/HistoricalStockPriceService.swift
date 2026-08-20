//
//  HistoricalStockPriceService.swift
//  EagleEye
//
//  A free, keyless source of historical daily stock closing prices, the
//  second piece (after `PTRDocumentParser`) toward computing the
//  "beats the market" metric from a member's raw disclosed transactions (see
//  `MarketPerformanceService`).
//
//  Backed by Stooq (https://stooq.com), which publishes daily OHLC history as
//  a plain CSV with no API key or signup required — matching the project's
//  preference for keyless sources over the paid services (e.g. Quiver) that
//  otherwise offer this.
//
//  Resolved prices are cached on-device (`HistoricalPriceCache`) keyed by
//  ticker + requested date, since a historical closing price never changes
//  once fetched. Beyond avoiding redundant requests, this lets the
//  "beats the market" computation for one member reuse a price another
//  member's computation already fetched (many members trade the same
//  handful of tickers around the same start/end-of-year dates), and lets
//  already-cached members' figures keep computing when Stooq is unreachable.
//
//  KNOWN ISSUE (found 2026-08-20, validating computed returns against real
//  filings — see TO DO.md): Stooq's `/q/d/l/` CSV endpoint now sits behind a
//  client-side JS proof-of-work challenge on every request (confirmed on both
//  stooq.com and stooq.pl), returning an HTML/JS page instead of CSV to any
//  plain HTTP client — curl, `URLSession`, this app. `parseCSV` sees no rows,
//  `closingPrice` throws `.noData`, and every non-cached lookup silently fails,
//  which makes `EstimatedPortfolioReturnCalculator` return nil even when a
//  member's transactions parse cleanly. This isn't a methodology bug — it's an
//  upstream outage of the only free, keyless source this was built on — but it
//  means the computed fallback currently can't resolve any ticker/date it
//  hasn't already cached. Needs a replacement price source.
//

import Foundation

/// Looks up a US-listed ticker's closing price on (or just before) a given
/// date from Stooq's free daily CSV feed.
struct HistoricalStockPriceService {
    var session: URLSession = .shared

    enum ServiceError: LocalizedError {
        case invalidTicker
        case badResponse(Int)
        case noData

        var errorDescription: String? {
            switch self {
            case .invalidTicker:
                "Not a valid ticker symbol."
            case .badResponse(let code):
                "Stooq returned HTTP \(code)."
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

        guard let start = Self.calendar.date(byAdding: .day, value: -Self.windowDays, to: date) else {
            throw ServiceError.invalidTicker
        }

        var components = URLComponents(string: "https://stooq.com/q/d/l/")!
        components.queryItems = [
            URLQueryItem(name: "s", value: "\(symbol.lowercased()).us"),
            URLQueryItem(name: "d1", value: Self.queryDateFormatter.string(from: start)),
            URLQueryItem(name: "d2", value: Self.queryDateFormatter.string(from: date)),
            URLQueryItem(name: "i", value: "d"),
        ]
        guard let url = components.url else { throw ServiceError.invalidTicker }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.badResponse(-1) }
        guard 200..<300 ~= http.statusCode else { throw ServiceError.badResponse(http.statusCode) }
        guard let text = String(data: data, encoding: .utf8) else { throw ServiceError.noData }

        guard let closest = Self.parseCSV(text).filter({ $0.date <= date }).max(by: { $0.date < $1.date }) else {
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

    /// Parses Stooq's `Date,Open,High,Low,Close,Volume` CSV into rows.
    /// Exposed for testing without a network fixture. Malformed rows —
    /// including the plain-text "No data" Stooq returns for an unknown
    /// ticker — are simply skipped.
    static func parseCSV(_ text: String) -> [(date: Date, close: Double)] {
        text.split(separator: "\n").dropFirst().compactMap { line in
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count >= 5,
                  let date = csvDateFormatter.date(from: String(fields[0])),
                  let close = Double(fields[4]) else {
                return nil
            }
            return (date, close)
        }
    }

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

    private static let csvDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

/// On-device cache of resolved closing prices, keyed by ticker + requested
/// date, so `HistoricalStockPriceService` doesn't re-fetch a price that
/// never changes and so members whose portfolios share a ticker can compute
/// even when Stooq can't be reached, as long as that ticker/date pair has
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
