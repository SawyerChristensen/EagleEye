//
//  AustraliaBill.swift
//  EagleEye
//
//  A bill before the Parliament of Australia. Kept as its own model rather than
//  folded into `Bill` / `UKBill` / `CanadaBill` / `IrelandBill`: a bill is
//  identified by a string "registerId", uses Australia's own stage vocabulary
//  ("Before First Chamber", "Passed", "Assented", "Not Proceeding"), is tagged
//  with the portfolio that introduced it, and carries none of the Congress.gov
//  identifiers `Bill` is built around — the same reasoning that kept
//  `StateBill`, `UKBill`, `CanadaBill`, and `IrelandBill` separate.
//
//  NOTE: no keyless machine-readable feed of Australian federal
//  bills-in-progress exists (the Federal Register of Legislation API carries
//  only enacted law + instruments; see `AustraliaParliamentService`), so this
//  model is currently never populated at runtime — `AustraliaBillsFeedView`
//  shows its error state. Retained so the screen and share-link plumbing exist
//  for when a source is found.
//
//  Scaffolding for the "implement Politica for Australia" expansion (see
//  `docs/InternationalExpansion.md`).
//

import Foundation

/// A bill moving through (or already assented by) the Parliament of Australia.
struct AustraliaBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Federal Register of Legislation's stable identifier for the bill,
    /// e.g. "C2024B00123".
    let registerID: String
    /// The bill's short title, e.g. "Migration Amendment Bill 2024".
    let title: String
    /// The long title / summary text, when the API supplies one.
    let summary: String?
    /// The chamber the bill was introduced in.
    let originatingChamber: AustraliaChamber
    /// The portfolio / minister that introduced the bill, when reported
    /// (e.g. "Treasury", "Home Affairs").
    let portfolio: String?
    /// The most recent stage the bill reached, e.g. "Before First Chamber",
    /// "Passed both Houses", "Assented". `nil` when not reported.
    let currentStage: String?
    /// Whether the bill has received Royal Assent (become an Act).
    let isAssented: Bool
    /// The date the bill was introduced, when reported.
    let introducedDate: Date?
    /// The date of the most recent update to the bill's record.
    let lastUpdated: Date?

    init(
        id: UUID = UUID(),
        registerID: String,
        title: String,
        summary: String? = nil,
        originatingChamber: AustraliaChamber = .house,
        portfolio: String? = nil,
        currentStage: String? = nil,
        isAssented: Bool = false,
        introducedDate: Date? = nil,
        lastUpdated: Date? = nil
    ) {
        self.id = id
        self.registerID = registerID
        self.title = title
        self.summary = summary
        self.originatingChamber = originatingChamber
        self.portfolio = portfolio
        self.currentStage = currentStage
        self.isAssented = isAssented
        self.introducedDate = introducedDate
        self.lastUpdated = lastUpdated
    }

    /// The bill's public page on the Federal Register of Legislation, shared
    /// from the detail screen.
    var publicURL: URL? {
        URL(string: "https://www.legislation.gov.au/\(registerID)")
    }

    /// A short status line for a feed row, e.g. "Assented" or
    /// "House · Before First Chamber".
    var statusDescription: String {
        if isAssented { return "Assented" }
        let stage = currentStage ?? "In progress"
        return "\(originatingChamber == .house ? "House" : "Senate") · \(stage)"
    }
}
