//
//  PTRDocumentParserTests.swift
//  EagleEyeTests
//
//  Fixtures are verbatim `PDFPage.string` extractions (joined the same way
//  `PTRDocumentParser` joins them) from two real House PTR filings pulled
//  from disclosures-clerk.house.gov: filing #20027933 (2025, clean glyphs)
//  and filing #20018586 (2021, a font that renders label text with dropped
//  or wrong-case letters — e.g. "Filing Status" as "F      S     : New").
//

import Testing
import Foundation
@testable import Politica

struct PTRDocumentParserTests {

    @Test func parsesCleanFiling() {
        let transactions = PTRDocumentParser.transactions(fromExtractedText: sample2025Text)
        #expect(transactions.count == 7)

        #expect(transactions[0].ticker == "CRWD")
        #expect(transactions[0].assetName == "CrowdStrike Holdings, Inc. - Class A Common Stock")
        #expect(transactions[0].transactionType == .purchase)
        #expect(transactions[0].amountRange == 1_001...15_000)
        #expect(transactions[0].transactionDate == date("03/07/2025"))
        #expect(transactions[0].notificationDate == date("03/07/2025"))

        // Two identically-named Dollar General rows filed on different dates
        // both need to survive as distinct transactions.
        #expect(transactions[1].ticker == "DG")
        #expect(transactions[1].transactionDate == date("03/07/2025"))
        #expect(transactions[2].ticker == "DG")
        #expect(transactions[2].transactionDate == date("03/03/2025"))
        #expect(transactions[2].notificationDate == date("03/04/2025"))

        // Goldman Sachs' transaction-type letter lands on the asset's own
        // line (short single-line asset name) rather than the dates' line —
        // a layout quirk the parser needs to tolerate.
        #expect(transactions[3].ticker == "GS")
        #expect(transactions[3].transactionType == .purchase)

        // An amount range split across a page-wrap line break.
        #expect(transactions[5].ticker == "IBIT")
        #expect(transactions[5].amountRange == 15_001...50_000)

        #expect(transactions[6].ticker == "TSLA")
    }

    @Test func parsesCorruptedFontFilingAndTickerlessCryptoAssets() {
        let transactions = PTRDocumentParser.transactions(fromExtractedText: sample2021Text)
        #expect(transactions.count == 7)

        #expect(transactions[0].ticker == "AAL")
        #expect(transactions[0].assetName == "American Airlines Group, Inc.")
        #expect(transactions[0].transactionType == .purchase)

        // Crypto rows carry no ticker, and their "Filing Status"/"Location"/
        // "Description" detail lines trail the row instead of leading it.
        #expect(transactions[1].ticker == nil)
        #expect(transactions[1].assetName == "DOGE Coin")
        #expect(transactions[1].transactionType == .purchase)
        #expect(transactions[1].transactionDate == date("04/01/2021", year: 2021))

        #expect(transactions[2].assetName == "DOGE Coin")
        #expect(transactions[2].transactionDate == date("04/14/2021", year: 2021))

        #expect(transactions[3].assetName == "EOS")
        #expect(transactions[4].assetName == "Ethereum Classic")
        #expect(transactions[5].assetName == "Stellar lumens")

        // A lowercase-corrupted ticker ("uAl") on the far side of a repeated
        // page-2 table header still resolves to a clean uppercase symbol.
        #expect(transactions[6].ticker == "UAL")
        #expect(transactions[6].assetName == "united Airlines Holdings, Inc.")
    }

    @Test func returnsEmptyForUnparsableText() {
        #expect(PTRDocumentParser.transactions(fromExtractedText: "").isEmpty)
        #expect(PTRDocumentParser.transactions(fromExtractedText: "no transactions here").isEmpty)
    }

    private func date(_ string: String, year: Int = 2025) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "MM/dd/yyyy"
        return formatter.date(from: string)
    }
}

private let sample2025Text = """
Filing ID #20027933
P        T           R
Clerk of the House of Representatives • Legislative Resource Center • B81 Cannon Building • Washington, DC 20515
F     I
Name: Hon. Marjorie Taylor Greene
Status: Member
State/District: GA14
T
ID Owner Asset Transaction
Date Notification
Type
Date
Amount Cap.
Gains >
$200?
CrowdStrike Holdings, Inc. - Class A
Common Stock (CRWD) [ST]
F      S     : New
P 03/07/2025 03/07/2025 $1,001 - $15,000
Dollar General Corporation Common
Stock (DG) [ST]
F      S     : New
P 03/07/2025 03/07/2025 $1,001 - $15,000
Dollar General Corporation Common
Stock (DG) [ST]
F      S     : New
P 03/03/2025 03/04/2025 $1,001 - $15,000
Goldman Sachs Group, Inc. (GS) [ST] P F      S     : New
03/07/2025 03/07/2025 $1,001 - $15,000
Impinj, Inc. - Common Stock (PI)
[ST]
F      S     : New
P 03/03/2025 03/04/2025 $1,001 - $15,000
iShares Bitcoin Trust ETF (IBIT) [ST] P 03/03/2025 03/04/2025 $15,001 -
$50,000
F      S     : New
Tesla, Inc. - Common Stock (TSLA)
[ST]
F      S     : New
P 03/07/2025 03/07/2025 $1,001 - $15,000
* For the complete list of asset type abbreviations, please visit https://fd.house.gov/reference/asset-type-codes.aspx.
I       P      O
Yes No
C                 S
I CERTIFY that the statements I have made on the attached Periodic Transaction Report are true, complete, and correct to the best of
my knowledge and belief. Further, I CERTIFY that I have disclosed all transactions as required by the STOCK Act.
Digitally Signed: Hon. Marjorie Taylor Greene , 03/09/2025
"""

private let sample2021Text = """
Filing ID #20018586
PerIODIC TrANSACTION rePOrT
Clerk of the House of Representatives • legislative Resource Center • 135 Cannon Building • Washington, DC 20515
fIler INfOrmATION
Name: Hon. Mark Dr Green
Status: Member
State/District: TN07
TrANSACTIONS
ID Owner Asset Transaction
Type
Date Notification
Date
Amount Cap.
Gains >
$200?
JT American Airlines Group, Inc.
(AAl) [ST]
FIlING STATuS: New
P 03/24/2021 03/24/2021 $1,001 - $15,000
JT DOGE Coin [OT] P 04/01/2021 04/01/2021 $1,001 - $15,000
FIlING STATuS: New
lOCATION: uS
DESCRIPTION: Crypto
JT DOGE Coin [OT] P 04/14/2021 04/14/2021 $1,001 - $15,000
FIlING STATuS: New
lOCATION: uS
DESCRIPTION: Crypto
JT EOS [OT] P 04/13/2021 04/13/2021 $1,001 - $15,000
FIlING STATuS: New
lOCATION: uS
DESCRIPTION: Crypto
JT Ethereum Classic [OT] P 04/13/2021 04/13/2021 $1,001 - $15,000
FIlING STATuS: New
lOCATION: uS
DESCRIPTION: Crypto
JT Stellar lumens [OT] P 04/13/2021 04/13/2021 $1,001 - $15,000
FIlING STATuS: New
ID Owner Asset Transaction
Type
Date Notification
Date
Amount Cap.
Gains >
$200?
lOCATION: uS
DESCRIPTION: Crypto
JT united Airlines Holdings, Inc.
(uAl) [ST]
FIlING STATuS: New
P 03/24/2021 03/24/2021 $1,001 - $15,000
* For the complete list of asset type abbreviations, please visit https://fd.house.gov/reference/asset-type-codes.aspx.
INITIAl PublIC OfferINGS
Yes No
CerTIfICATION AND SIGNATure
I CERTIFY that the statements I have made on the attached Periodic Transaction Report are true, complete, and correct to the
best of my knowledge and belief. Further, I CERTIFY that I have disclosed all transactions as required by the STOCK Act.
Digitally Signed: Hon. Mark Dr Green , 04/15/2021
"""
