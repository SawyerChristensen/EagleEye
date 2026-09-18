//
//  StateBill.swift
//  EagleEye
//
//  A bill on a state legislature's current session master list, at whatever
//  stage LegiScan currently reports it — unlike `StateLaw`, which only covers
//  bills already signed. Kept as its own model rather than folded into
//  `Bill`, since LegiScan's master list carries none of that model's
//  congressional fields (roll-call votes, sponsors, `Congress.gov` stage
//  vocabulary) — the same reasoning that kept `StateLegislator` separate from
//  `Representative`.
//

import Foundation

/// The coarse stage LegiScan's `getMasterList` reports for a bill, via its
/// numeric `status` field.
enum StateBillStatus: Int, Codable, Hashable {
    case introduced = 1
    case engrossed = 2
    case enrolled = 3
    case passed = 4
    case vetoed = 5
    case failed = 6

    /// Localized. The literals are spelled out (not looked up from a raw value)
    /// so the compiler extracts them into the String Catalog.
    var displayLabel: String {
        switch self {
        case .introduced: String(localized: "Introduced", comment: "State bill status.")
        case .engrossed: String(localized: "Engrossed", comment: "State bill status: passed one chamber in its amended form.")
        case .enrolled: String(localized: "Enrolled", comment: "State bill status: passed both chambers, awaiting the governor.")
        case .passed: String(localized: "Passed", comment: "State bill status: became law.")
        case .vetoed: String(localized: "Vetoed", comment: "State bill status.")
        case .failed: String(localized: "Failed", comment: "State bill status.")
        }
    }

    var symbolName: String {
        switch self {
        case .introduced: "doc.text"
        case .engrossed: "arrow.right.doc.on.clipboard"
        case .enrolled: "checkmark.seal"
        case .passed: "checkmark.circle.fill"
        case .vetoed: "xmark.circle.fill"
        case .failed: "xmark.circle"
        }
    }

    /// A loose color hint consumed by `StateBillStatusBadge`, matching the
    /// string-keyed convention `BillStatus.tint` uses for `StatusBadge`.
    var tint: String {
        switch self {
        case .passed, .enrolled: "green"
        case .vetoed, .failed: "red"
        case .introduced, .engrossed: "blue"
        }
    }
}

/// A single bill from a state legislature's current session, as reported by
/// LegiScan's master list.
struct StateBill: Identifiable, Codable, Hashable {
    let id: UUID
    let title: String
    /// A one- or two-sentence plain-language description of what the bill does.
    let summary: String
    /// The date of the bill's most recent status change.
    let statusDate: Date
    let status: StateBillStatus
    /// Two-letter postal code, matching `Governor.state`.
    let state: String
    /// Link to the bill's official state-legislature page, when available.
    let sourceURL: URL?

    init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        statusDate: Date,
        status: StateBillStatus,
        state: String,
        sourceURL: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.statusDate = statusDate
        self.status = status
        self.state = state
        self.sourceURL = sourceURL
    }
}
