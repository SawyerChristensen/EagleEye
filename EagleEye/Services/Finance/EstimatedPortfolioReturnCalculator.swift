//
//  EstimatedPortfolioReturnCalculator.swift
//  EagleEye
//
//  Computes an estimated per-member portfolio return from a member's parsed
//  PTR transactions — the in-app counterpart to the hand-curated Unusual
//  Whales snapshot in `MarketPerformanceService`. Mirrors that snapshot's
//  documented methodology (the value of stock held at the start of the year
//  vs. the end) but built from `PTRDocumentParser` output and
//  `HistoricalStockPriceService` closing prices instead of a published report.
//
//  Approximation: PTR disclosures only ever give a dollar range for each
//  trade, never a share count, so a transaction's size is estimated as its
//  amount range's midpoint. A purchase is treated as a position held from its
//  transaction date through year-end; a sale (full or partial) is treated as
//  a position held from the start of the year through its transaction date,
//  since we don't know when a sold position was originally bought. Exchanges
//  carry no clear buy/sell direction and are skipped. Each transaction's
//  price-return is then weighted by its dollar amount to produce one blended
//  portfolio return — the same "weight by disclosed size" idea the STOCK Act's
//  range reporting forces on any estimate of this kind.
//

import Foundation

/// Builds an estimated annual portfolio return from a member's disclosed
/// transactions, for the year they cover.
enum EstimatedPortfolioReturnCalculator {
    /// Computes a dollar-weighted estimated return, in percent, for `year`
    /// from a member's disclosed transactions. Returns `nil` when none of the
    /// transactions yield a usable price pair — no ticker, no date, prices
    /// unavailable, or every transaction was an exchange or fell outside
    /// `year`.
    static func estimatedReturnPercent(
        for transactions: [PTRTransaction],
        year: Int,
        priceService: HistoricalStockPriceService = HistoricalStockPriceService()
    ) async -> Double? {
        guard let startOfYear = date(year: year, month: 1, day: 1),
              let endOfYear = date(year: year, month: 12, day: 31) else {
            return nil
        }

        var weightedReturnSum = 0.0
        var weightSum = 0.0

        for transaction in transactions {
            guard let ticker = transaction.ticker,
                  let transactionDate = transaction.transactionDate,
                  calendar.component(.year, from: transactionDate) == year else {
                continue
            }

            let entryDate: Date
            let exitDate: Date
            switch transaction.transactionType {
            case .purchase:
                entryDate = transactionDate
                exitDate = endOfYear
            case .saleFull, .salePartial:
                entryDate = startOfYear
                exitDate = transactionDate
            case .exchange:
                continue
            }

            guard let entryPrice = try? await priceService.closingPrice(forTicker: ticker, on: entryDate),
                  let exitPrice = try? await priceService.closingPrice(forTicker: ticker, on: exitDate),
                  entryPrice > 0 else {
                continue
            }

            let weight = Double(transaction.amountRange.lowerBound + transaction.amountRange.upperBound) / 2
            let transactionReturn = (exitPrice - entryPrice) / entryPrice

            weightedReturnSum += transactionReturn * weight
            weightSum += weight
        }

        guard weightSum > 0 else { return nil }
        return (weightedReturnSum / weightSum) * 100
    }

    private static func date(year: Int, month: Int, day: Int) -> Date? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components)
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()
}
