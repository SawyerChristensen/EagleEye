//
//  PTRDocumentParser.swift
//  EagleEye
//
//  Extracts disclosed stock trades from a Periodic Transaction Report PDF's
//  raw text — the first step toward the quantitative "beats the market"
//  metric (see the note atop `FinancialDisclosureService`).
//
//  PDFKit's page text extraction collapses the report's table into a flat,
//  column-order-scrambled stream, and some filers' PDFs render label text
//  with corrupted or dropped glyphs (e.g. "Filing Status" can come out as
//  "F      S     : New", leaving a lone "S" sitting in the stream). Rather
//  than depend on line position, this anchors on each row's
//  "(TICKER) [ASSET_TYPE]" marker — plain ASCII brackets that survive intact
//  even when nearby label text doesn't — and scans the text between
//  consecutive anchors for that row's dates, amount range, and
//  transaction-type letter, rejecting any P/S/E-like token immediately
//  followed by a colon, since that marks a mangled label artifact rather than
//  a real transaction type.
//
//  A dropped glyph in a filer's corrupted font doesn't just vanish from the
//  extracted string — it leaves a literal NUL character behind. Those NULs
//  don't match `\s` in NSRegularExpression, so they're stripped up front;
//  otherwise one sitting between a mangled label's lone "S" and its colon
//  (e.g. "S\0\0\0\0\0: New") would defeat the colon-adjacency check below and
//  the "S" would be mistaken for a real sale.
//
//  Verified against real filings pulled from disclosures-clerk.house.gov,
//  including one with clean glyphs (a 2025 filing) and one with a corrupted,
//  case-scrambled font (a 2021 filing) — see PTRDocumentParserTests.
//

import Foundation
import PDFKit

enum PTRDocumentParser {
    /// Parses every disclosed transaction out of a PTR PDF's bytes. Returns an
    /// empty list if the PDF can't be loaded.
    static func transactions(from pdfData: Data) -> [PTRTransaction] {
        guard let document = PDFDocument(data: pdfData) else { return [] }
        let text = (0..<document.pageCount)
            .compactMap { document.page(at: $0)?.string }
            .joined(separator: "\n")
        return transactions(fromExtractedText: text)
    }

    /// Parses transactions from already-extracted page text (`PDFPage.string`),
    /// exposed directly so the parsing logic can be tested without a PDF
    /// fixture.
    static func transactions(fromExtractedText rawText: String) -> [PTRTransaction] {
        let text = rawText.replacingOccurrences(of: "\0", with: "")
        let fullRange = NSRange(text.startIndex..., in: text)
        let anchors = anchorRegex.matches(in: text, range: fullRange)
        guard !anchors.isEmpty else { return [] }

        let footerLocation = text.range(of: footerMarker).map { NSRange($0, in: text).location }
        let textLength = (text as NSString).length

        return anchors.enumerated().compactMap { index, anchor in
            let rowStart = anchor.range.location + anchor.range.length
            var rowEnd = index + 1 < anchors.count ? anchors[index + 1].range.location : textLength
            if let footerLocation, footerLocation > rowStart { rowEnd = min(rowEnd, footerLocation) }
            guard rowEnd > rowStart,
                  let rowRange = Range(NSRange(location: rowStart, length: rowEnd - rowStart), in: text) else {
                return nil
            }
            let rowText = String(text[rowRange])

            guard let transactionType = extractTransactionType(in: rowText),
                  let amountRange = extractAmountRange(in: rowText) else { return nil }

            let dates = extractDates(in: rowText)
            let ticker = Range(anchor.range(at: 1), in: text).map { String(text[$0]).uppercased() }

            return PTRTransaction(
                assetName: extractAssetName(precedingLocation: anchor.range.location, in: text),
                ticker: ticker,
                transactionType: transactionType,
                transactionDate: dates.first,
                notificationDate: dates.count > 1 ? dates[1] : nil,
                amountRange: amountRange
            )
        }
    }

    // MARK: - Row field extraction

    private static func extractTransactionType(in rowText: String) -> PTRTransaction.TransactionType? {
        let range = NSRange(rowText.startIndex..., in: rowText)
        guard let match = transactionTypeRegex.firstMatch(in: rowText, range: range),
              let swiftRange = Range(match.range, in: rowText) else { return nil }
        let token = rowText[swiftRange].trimmingCharacters(in: .whitespacesAndNewlines)
        switch token.first {
        case "P": return .purchase
        case "E": return .exchange
        case "S": return token.count == 1 ? .saleFull : .salePartial
        default: return nil
        }
    }

    private static func extractAmountRange(in rowText: String) -> ClosedRange<Int>? {
        let range = NSRange(rowText.startIndex..., in: rowText)
        guard let match = amountRegex.firstMatch(in: rowText, range: range) else { return nil }
        let numbers = (1...2).compactMap { group -> Int? in
            guard let r = Range(match.range(at: group), in: rowText) else { return nil }
            return Int(rowText[r].filter(\.isNumber))
        }
        guard numbers.count == 2, numbers[0] <= numbers[1] else { return nil }
        return numbers[0]...numbers[1]
    }

    private static func extractDates(in rowText: String) -> [Date] {
        let range = NSRange(rowText.startIndex..., in: rowText)
        return dateRegex.matches(in: rowText, range: range).compactMap {
            guard let r = Range($0.range, in: rowText) else { return nil }
            return dateFormatter.date(from: String(rowText[r]))
        }
    }

    /// Walks backward from an anchor's start, collecting whole preceding lines
    /// as the asset name until a line that looks like a date, dollar amount,
    /// or a "Label: value" field — those belong to the previous row's
    /// trailing detail fields, not this row's name.
    private static func extractAssetName(precedingLocation location: Int, in text: String) -> String {
        guard let anchorIndex = Range(NSRange(location: location, length: 0), in: text)?.lowerBound else { return "" }
        let preceding = text[text.startIndex..<anchorIndex]
        var collected: [Substring] = []
        for line in preceding.split(separator: "\n", omittingEmptySubsequences: false).reversed() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.contains(":") || trimmed.contains("$") { break }
            collected.append(line)
            if collected.count >= 4 { break }
        }
        let joined = collected.reversed().map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
        return stripOwnerCode(joined)
    }

    /// Strips a leading joint/spouse/dependent-child owner code ("JT", "SP",
    /// "DC") off the asset name, if present.
    private static func stripOwnerCode(_ name: String) -> String {
        for code in ["JT", "SP", "DC"] where name.hasPrefix(code + " ") {
            return String(name.dropFirst(code.count)).trimmingCharacters(in: .whitespaces)
        }
        return name
    }

    // MARK: - Patterns

    private static let footerMarker = "For the complete list of asset type abbreviations"

    /// Matches a row's "(TICKER) [TYPE]" or ticker-less "[TYPE]" marker. Case
    /// is accepted loosely on both groups since some filings' fonts render
    /// letters in the wrong case (e.g. a ticker printed as "uAl" instead of
    /// "UAL") — the ticker is uppercased after capture.
    private static let anchorRegex = try! NSRegularExpression(
        pattern: #"(?:\(([A-Za-z][A-Za-z0-9.]{0,6})\))?\s*\[[A-Za-z]{1,4}\]"#
    )

    /// A transaction-type token not immediately followed by a colon — a colon
    /// means it's actually a lone letter salvaged from a mangled "Status:" (or
    /// similar) label, not the real transaction type.
    private static let transactionTypeRegex = try! NSRegularExpression(
        pattern: #"\bP\b(?!\s*:)|S\s*\(partial\)(?!\s*:)|\bS\b(?!\s*:)|\bE\b(?!\s*:)"#
    )

    private static let amountRegex = try! NSRegularExpression(
        pattern: #"\$([0-9,]+)\s*-\s*\$([0-9,]+)"#
    )

    private static let dateRegex = try! NSRegularExpression(
        pattern: #"\d{2}/\d{2}/\d{4}"#
    )

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "MM/dd/yyyy"
        return formatter
    }()
}
