//
//  IrelandBill.swift
//  EagleEye
//
//  A bill before the Oireachtas, as reported by `api.oireachtas.ie`'s
//  `/legislation` endpoint. Kept as its own model rather than folded into `Bill`
//  / `UKBill` / `CanadaBill`: the Oireachtas identifies a bill by a number +
//  year pair scoped to nothing else, uses its own five-stage vocabulary, marks
//  bills "Government" vs. "Private Member" by source, and carries none of the
//  Congress.gov identifiers `Bill` is built around — the same reasoning that
//  kept `StateBill`, `UKBill`, and `CanadaBill` separate.
//
//  Scaffolding for the "implement Politica for Ireland" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A bill moving through (or already enacted by) the Oireachtas.
struct IrelandBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The bill number within its year, e.g. "82".
    let billNo: String
    /// The year the bill was introduced, e.g. "2026". A bill is identified by the
    /// `billNo` + `billYear` pair.
    let billYear: String
    /// The bill's short title, e.g. "Railway Safety Bill 2026".
    let title: String
    /// The long title / purpose text, when the API supplies one. The source field
    /// is lightly HTML-formatted; callers strip it for display.
    let summary: String?
    /// The overall status as the API reports it, e.g. "Current", "Enacted",
    /// "Withdrawn", "Lapsed". `nil` when not reported.
    let status: String?
    /// The most recent stage the bill reached, e.g. "First Stage",
    /// "Committee Stage", "Enacted". `nil` when not reported.
    let currentStage: String?
    /// The name of the bill's primary sponsor.
    let sponsor: String?
    /// Who brought the bill: "Government" or "Private Member".
    let source: String?
    /// The house the bill was introduced in.
    let originatingHouse: IrelandHouse
    /// Whether the bill has been signed into law (an `act` record exists).
    let isEnacted: Bool
    /// The date of the most recent update to the bill's record.
    let lastUpdated: Date?

    init(
        id: UUID = UUID(),
        billNo: String,
        billYear: String,
        title: String,
        summary: String? = nil,
        status: String? = nil,
        currentStage: String? = nil,
        sponsor: String? = nil,
        source: String? = nil,
        originatingHouse: IrelandHouse = .dail,
        isEnacted: Bool = false,
        lastUpdated: Date? = nil
    ) {
        self.id = id
        self.billNo = billNo
        self.billYear = billYear
        self.title = title
        self.summary = summary
        self.status = status
        self.currentStage = currentStage
        self.sponsor = sponsor
        self.source = source
        self.originatingHouse = originatingHouse
        self.isEnacted = isEnacted
        self.lastUpdated = lastUpdated
    }

    /// e.g. "82 of 2026".
    var number: String { "\(billNo) of \(billYear)" }

    /// The bill's public page on `oireachtas.ie`, shared from the detail screen.
    /// A bill is identified by its number + year pair.
    var publicURL: URL? {
        URL(string: "https://www.oireachtas.ie/en/bills/bill/\(billYear)/\(billNo)/")
    }

    /// A short status line for a feed row, e.g. "Enacted" or
    /// "Dáil · Committee Stage".
    var statusDescription: String {
        if isEnacted { return "Enacted" }
        let stage = currentStage ?? status ?? "In progress"
        return "\(originatingHouse == .dail ? "Dáil" : "Seanad") · \(stage)"
    }
}
