//
//  EstimatedPortfolioReturnCalculatorTests.swift
//  EagleEyeTests
//
//  Covers the paths that don't require a network-backed price lookup: cases
//  where the calculator should bail out to `nil` before ever calling
//  `HistoricalStockPriceService`. The priced happy path is exercised by
//  network-backed integration testing rather than here.
//

import Testing
import Foundation
@testable import EagleEye

struct EstimatedPortfolioReturnCalculatorTests {

    @Test func returnsNilForNoTransactions() async {
        let result = await EstimatedPortfolioReturnCalculator.estimatedReturnPercent(
            for: [],
            year: 2025
        )
        #expect(result == nil)
    }

    @Test func returnsNilWhenEveryTransactionIsAnExchange() async {
        let transactions = [
            transaction(ticker: "CRWD", type: .exchange, date: date("03/07/2025")),
        ]
        let result = await EstimatedPortfolioReturnCalculator.estimatedReturnPercent(
            for: transactions,
            year: 2025
        )
        #expect(result == nil)
    }

    @Test func returnsNilWhenTickerIsMissing() async {
        let transactions = [
            transaction(ticker: nil, type: .purchase, date: date("03/07/2025")),
        ]
        let result = await EstimatedPortfolioReturnCalculator.estimatedReturnPercent(
            for: transactions,
            year: 2025
        )
        #expect(result == nil)
    }

    @Test func returnsNilWhenTransactionDateIsMissing() async {
        let transactions = [
            transaction(ticker: "CRWD", type: .purchase, date: nil),
        ]
        let result = await EstimatedPortfolioReturnCalculator.estimatedReturnPercent(
            for: transactions,
            year: 2025
        )
        #expect(result == nil)
    }

    @Test func returnsNilWhenTransactionFallsOutsideRequestedYear() async {
        let transactions = [
            transaction(ticker: "CRWD", type: .purchase, date: date("03/07/2024")),
        ]
        let result = await EstimatedPortfolioReturnCalculator.estimatedReturnPercent(
            for: transactions,
            year: 2025
        )
        #expect(result == nil)
    }

    private func transaction(
        ticker: String?,
        type: PTRTransaction.TransactionType,
        date: Date?
    ) -> PTRTransaction {
        PTRTransaction(
            assetName: "Test Asset",
            ticker: ticker,
            transactionType: type,
            transactionDate: date,
            notificationDate: date,
            amountRange: 1_001...15_000
        )
    }

    private func date(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "MM/dd/yyyy"
        return formatter.date(from: string)
    }
}
