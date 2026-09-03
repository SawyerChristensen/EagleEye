//
//  UKMember.swift
//  EagleEye
//
//  A member of the UK Parliament, tracked separately from `Representative`
//  since Westminster members carry none of that model's Congress.gov fields
//  (Bioguide ID, committees, US-party enum) and instead carry a Parliament
//  member ID and a UK party name drawn from a much longer list of parties.
//
//  Scaffolding for the "implement Politica for the United Kingdom" expansion
//  (see `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A chamber of the UK Parliament. `members-api` / `bills-api` both encode this
/// as an integer (1 = Commons, 2 = Lords); this mirrors that split.
enum UKHouse: Int, Codable, Hashable {
    case commons = 1
    case lords = 2

    /// e.g. "House of Commons".
    var displayName: String {
        switch self {
        case .commons: "House of Commons"
        case .lords: "House of Lords"
        }
    }

    /// The title a member of this house holds, e.g. "MP" / "Member of the Lords".
    var memberTitle: String {
        switch self {
        case .commons: "MP"
        case .lords: "Member of the House of Lords"
        }
    }
}

/// A sitting member of the UK Parliament — a Commons MP or a member of the Lords.
struct UKMember: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    /// The full party name as Parliament reports it, e.g. "Labour",
    /// "Conservative", "Scottish National Party" — kept as a raw string rather
    /// than an enum, since the UK has a long and shifting list of parties.
    let party: String
    /// A short party label when Parliament supplies one, e.g. "Lab", "Con".
    let partyAbbreviation: String?
    let house: UKHouse
    /// The Commons constituency the member represents; `nil` for Lords members,
    /// who sit for no geographic seat.
    let constituency: String?
    /// When the member's current spell in this house began.
    let membershipStart: Date?
    /// Parliament's stable numeric identifier for this person, usable to fetch
    /// further per-member detail (contact, interests, voting record) later.
    let parliamentID: Int
    /// The member's official portrait, when Parliament publishes one.
    let thumbnailURL: URL?

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        partyAbbreviation: String? = nil,
        house: UKHouse,
        constituency: String? = nil,
        membershipStart: Date? = nil,
        parliamentID: Int,
        thumbnailURL: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.partyAbbreviation = partyAbbreviation
        self.house = house
        self.constituency = constituency
        self.membershipStart = membershipStart
        self.parliamentID = parliamentID
        self.thumbnailURL = thumbnailURL
    }

    /// e.g. "MP · Islington North (Labour)" or "Member of the House of Lords (Crossbench)".
    var roleDescription: String {
        if let constituency, !constituency.isEmpty {
            return "\(house.memberTitle) · \(constituency) (\(party))"
        }
        return "\(house.memberTitle) (\(party))"
    }

    /// The member's public profile on the UK Parliament website — the same
    /// numeric `parliamentID` keys `members.parliament.uk`.
    var publicProfileURL: URL? {
        URL(string: "https://members.parliament.uk/member/\(parliamentID)/contact")
    }
}
