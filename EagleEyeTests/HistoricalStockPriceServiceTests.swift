//
//  HistoricalStockPriceServiceTests.swift
//  EagleEyeTests
//
//  Covers `parseChartJSON`, the pure piece of `HistoricalStockPriceService`
//  that doesn't require a network fixture. The payload shape mirrors what
//  Yahoo Finance's `/v8/finance/chart/` endpoint actually returns for a
//  daily series.
//

import Testing
import Foundation
@testable import Politica

struct HistoricalStockPriceServiceTests {

    @Test func parsesDailyRows() {
        let json = """
        {"chart":{"result":[{"timestamp":[1741003800,1741090200],
        "indicators":{"quote":[{"close":[10.20,10.75]}]}}],"error":null}}
        """
        let rows = HistoricalStockPriceService.parseChartJSON(Data(json.utf8))
        #expect(rows.count == 2)
        #expect(rows[0].close == 10.20)
        #expect(rows[1].close == 10.75)
    }

    @Test func skipsErrorResponse() {
        // What Yahoo returns for an unrecognized ticker.
        let json = """
        {"chart":{"result":null,"error":{"code":"Not Found","description":"No data found, symbol may be delisted"}}}
        """
        let rows = HistoricalStockPriceService.parseChartJSON(Data(json.utf8))
        #expect(rows.isEmpty)
    }

    @Test func skipsNullCloses() {
        let json = """
        {"chart":{"result":[{"timestamp":[1741003800,1741090200],
        "indicators":{"quote":[{"close":[10.20,null]}]}}],"error":null}}
        """
        let rows = HistoricalStockPriceService.parseChartJSON(Data(json.utf8))
        #expect(rows.count == 1)
        #expect(rows[0].close == 10.20)
    }

    @Test func skipsMalformedPayload() {
        let rows = HistoricalStockPriceService.parseChartJSON(Data("not json".utf8))
        #expect(rows.isEmpty)
    }
}
