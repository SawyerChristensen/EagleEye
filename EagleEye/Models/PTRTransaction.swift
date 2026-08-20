//
//  PTRTransaction.swift
//  EagleEye
//
//  One disclosed stock trade from a member's Periodic Transaction Report
//  (Schedule B), as extracted by `PTRDocumentParser`.
//

import Foundation

struct PTRTransaction: Equatable {
    enum TransactionType: Equatable {
        case purchase
        case saleFull
        case salePartial
        case exchange
    }

    /// The disclosed security's name, as printed (may span several lines in
    /// the source PDF, collapsed here to one line).
    let assetName: String

    /// The ticker symbol, when the asset is a traded equity/ETF/fund. Assets
    /// like cryptocurrency or private holdings carry no ticker.
    let ticker: String?

    let transactionType: TransactionType
    let transactionDate: Date?
    let notificationDate: Date?

    /// The disclosed amount range in dollars, e.g. 1_001...15_000.
    let amountRange: ClosedRange<Int>
}
