//
//  HistoricalStockPriceServiceTests.swift
//  EagleEyeTests
//
//  Covers `parseCSV`, the pure piece of `HistoricalStockPriceService` that
//  doesn't require a network fixture. The row shape mirrors what Stooq's
//  `/q/d/l/` endpoint actually returns for a daily series.
//

import Testing
import Foundation
@testable import EagleEye

struct HistoricalStockPriceServiceTests {

    @Test func parsesDailyRows() {
        let csv = """
        Date,Open,High,Low,Close,Volume
        2025-03-03,10.00,10.50,9.80,10.20,1000000
        2025-03-04,10.20,10.90,10.10,10.75,1200000
        """
        let rows = HistoricalStockPriceService.parseCSV(csv)
        #expect(rows.count == 2)
        #expect(rows[0].close == 10.20)
        #expect(rows[1].close == 10.75)
    }

    @Test func skipsNoDataResponse() {
        // What Stooq returns in place of a CSV for an unrecognized ticker.
        let rows = HistoricalStockPriceService.parseCSV("No data")
        #expect(rows.isEmpty)
    }

    @Test func skipsMalformedRows() {
        let csv = """
        Date,Open,High,Low,Close,Volume
        2025-03-03,10.00,10.50,9.80,10.20,1000000
        not,a,valid,row
        """
        let rows = HistoricalStockPriceService.parseCSV(csv)
        #expect(rows.count == 1)
    }
}
