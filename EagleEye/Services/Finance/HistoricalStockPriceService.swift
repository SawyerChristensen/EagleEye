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
        return closest.close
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
