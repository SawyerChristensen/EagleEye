//
//  StateLegislator.swift
//  EagleEye
//
//  A member of a state legislature, tracked separately from `Representative`
//  since state legislators carry none of that model's congressional fields
//  (Bioguide ID, committees, sponsored bills, funders, and so on) and instead
//  carry a LegiScan person identifier.
//

import Foundation

/// The chamber of a state legislature a `StateLegislator` sits in. LegiScan
/// normalizes every state's chamber-specific naming (Assembly, House of
/// Delegates, General Assembly, ...) onto this same upper/lower split via its
/// `role_id`, so this holds regardless of the state's own terminology.
enum StateLegislativeChamber: String, Codable {
    case upper
    case lower

    /// e.g. "State Senator" / "State Representative".
    var displayName: String {
        switch self {
        case .upper: "State Senator"
        case .lower: "State Representative"
        }
    }
}

/// A member of a state's legislature.
struct StateLegislator: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let party: Party
    let chamber: StateLegislativeChamber
    /// Two-letter postal code, matching `Governor.state`.
    let state: String
    /// The legislator's district as LegiScan reports it, e.g. "SD-015" or
    /// "HD-042" — kept as LegiScan's own string rather than parsed into a
    /// number since the format varies by state and chamber.
    let district: String
    /// LegiScan's internal identifier for this person, stable across
    /// sessions — usable to fetch further per-legislator detail later.
    let legiscanPeopleID: Int

    init(
        id: UUID = UUID(),
        name: String,
        party: Party,
        chamber: StateLegislativeChamber,
        state: String,
        district: String,
        legiscanPeopleID: Int
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.chamber = chamber
        self.state = state
        self.district = district
        self.legiscanPeopleID = legiscanPeopleID
    }

    /// e.g. "State Senator · California (D)".
    var roleDescription: String {
        "\(chamber.displayName) · \(MapBoundary.stateName(for: state)) (\(party.abbreviation))"
    }

    /// No stable public per-legislator web page is keyed by LegiScan's
    /// `legiscanPeopleID` — LegiScan's own legislator pages use a name slug and
    /// its data API is key-gated — so this is `nil` for now.
    var publicProfileURL: URL? { nil }
}
