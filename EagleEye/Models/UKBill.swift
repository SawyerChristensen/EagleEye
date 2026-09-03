//
//  UKBill.swift
//  EagleEye
//
//  A bill before the UK Parliament, as reported by `bills-api.parliament.uk`.
//  Kept as its own model rather than folded into `Bill`, since the Westminster
//  bill lifecycle (readings, committee stage, ping-pong between the two houses,
//  Royal Assent) uses a stage vocabulary of its own and carries none of the
//  Congress.gov identifiers `Bill` is built around — the same reasoning that
//  kept `StateBill` separate.
//
//  Scaffolding for the "implement Politica for the United Kingdom" expansion
//  (see `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A bill moving through (or already passed by) the UK Parliament.
struct UKBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The bill's short title, e.g. "Renters (Reform) Bill".
    let title: String
    /// A one- or two-sentence plain-language description of the bill's purpose,
    /// when `bills-api` supplies a long title / summary.
    let summary: String?
    /// The current stage as Parliament describes it, e.g. "2nd reading",
    /// "Committee stage", "Royal Assent". `nil` when not yet reported.
    let currentStage: String?
    /// The house the bill started in.
    let originatingHouse: UKHouse
    /// Whether the bill has received Royal Assent and is now an Act of Parliament.
    let isAct: Bool
    /// The date of the most recent update to the bill's record.
    let lastUpdated: Date?
    /// Parliament's stable numeric identifier for the bill, usable to fetch the
    /// full stage history and sponsors later.
    let parliamentID: Int

    init(
        id: UUID = UUID(),
        title: String,
        summary: String? = nil,
        currentStage: String? = nil,
        originatingHouse: UKHouse,
        isAct: Bool = false,
        lastUpdated: Date? = nil,
        parliamentID: Int
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.currentStage = currentStage
        self.originatingHouse = originatingHouse
        self.isAct = isAct
        self.lastUpdated = lastUpdated
        self.parliamentID = parliamentID
    }

    /// A short status line for a feed row, e.g. "Act of Parliament" or
    /// "Commons · Committee stage".
    var statusDescription: String {
        if isAct { return "Act of Parliament" }
        let stage = currentStage ?? "In progress"
        return "\(originatingHouse == .commons ? "Commons" : "Lords") · \(stage)"
    }

    /// The bill's public page on `bills.parliament.uk`, shared from the detail
    /// screen. Built from Parliament's stable numeric ID.
    var publicURL: URL? {
        URL(string: "https://bills.parliament.uk/bills/\(parliamentID)")
    }
}
