//
//  CanadaBill.swift
//  EagleEye
//
//  A bill before the Parliament of Canada, as reported by LEGISinfo
//  (`parl.ca/legisinfo`). Kept as its own model rather than folded into `Bill`
//  or `UKBill`: LEGISinfo identifies a bill by a Canadian number code
//  (e.g. "C-30" / "S-1") scoped to a parliament + session, uses its own stage
//  vocabulary, and carries none of the Congress.gov identifiers `Bill` is built
//  around — the same reasoning that kept `StateBill` and `UKBill` separate.
//
//  Scaffolding for the "implement Politica for Canada" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A bill moving through (or already passed by) the Parliament of Canada.
struct CanadaBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// LEGISinfo's number code, e.g. "C-30" (House bill) or "S-1" (Senate bill).
    let number: String
    /// The bill's short title when LEGISinfo has one, otherwise its long title.
    let title: String
    /// The plain-language legislative summary, when LEGISinfo supplies one. The
    /// source field is lightly HTML-formatted; callers strip it for display.
    let summary: String?
    /// The current status as LEGISinfo describes it, e.g. "At second reading in
    /// the House of Commons", "Royal assent received". `nil` when not reported.
    let status: String?
    /// The name of the member who sponsored the bill.
    let sponsor: String?
    /// The chamber the bill was introduced in.
    let originatingChamber: CanadaChamber
    /// Whether this is a government bill (as opposed to a private member's bill).
    let isGovernmentBill: Bool
    /// Whether the bill has received Royal Assent and is now law.
    let receivedRoyalAssent: Bool
    /// The parliament + session the bill belongs to (a number code is only unique
    /// within a session), usable to fetch the full record later.
    let parliamentNumber: Int
    let sessionNumber: Int
    /// The date of the most recent event on the bill's record.
    let lastEvent: Date?

    init(
        id: UUID = UUID(),
        number: String,
        title: String,
        summary: String? = nil,
        status: String? = nil,
        sponsor: String? = nil,
        originatingChamber: CanadaChamber = .commons,
        isGovernmentBill: Bool = false,
        receivedRoyalAssent: Bool = false,
        parliamentNumber: Int,
        sessionNumber: Int,
        lastEvent: Date? = nil
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.summary = summary
        self.status = status
        self.sponsor = sponsor
        self.originatingChamber = originatingChamber
        self.isGovernmentBill = isGovernmentBill
        self.receivedRoyalAssent = receivedRoyalAssent
        self.parliamentNumber = parliamentNumber
        self.sessionNumber = sessionNumber
        self.lastEvent = lastEvent
    }

    /// A short status line for a feed row, e.g. "C-30 · Royal assent received".
    var statusDescription: String {
        if receivedRoyalAssent { return "\(number) · Royal assent received" }
        return "\(number) · \(status ?? "In progress")"
    }

    /// The bill's public page on `parl.ca/legisinfo`, shared from the detail
    /// screen. A number code is only unique within a parliament + session, so
    /// both scope the path.
    var publicURL: URL? {
        URL(string: "https://www.parl.ca/legisinfo/en/bill/\(parliamentNumber)-\(sessionNumber)/\(number.lowercased())")
    }
}
