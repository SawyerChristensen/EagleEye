//
//  CanadaMember.swift
//  EagleEye
//
//  A member of the Parliament of Canada, tracked separately from
//  `Representative` (and from `UKMember`): the House of Commons publishes its
//  roster through the ourcommons.ca XML exports, keyed by a Parliament "PersonId"
//  and carrying a Canadian caucus name and a federal riding rather than any of
//  the Congress.gov fields `Representative` is built around.
//
//  Scaffolding for the "implement Politica for Canada" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task.
//

import Foundation

/// A chamber of the Parliament of Canada. The House of Commons is elected and
/// drives everything the app currently needs; the Senate is appointed and is
/// kept here only so a member can say which chamber it sits in.
enum CanadaChamber: String, Codable, Hashable {
    case commons
    case senate

    /// e.g. "House of Commons".
    var displayName: String {
        switch self {
        case .commons: "House of Commons"
        case .senate: "Senate"
        }
    }

    /// The title a member of this chamber holds.
    var memberTitle: String {
        switch self {
        case .commons: "MP"
        case .senate: "Senator"
        }
    }

    /// Maps the APIs' chamber strings ("House of Commons" / "Senate") onto the
    /// enum, defaulting to the Commons.
    init(name: String?) {
        self = name?.lowercased().contains("senate") == true ? .senate : .commons
    }
}

/// A sitting member of the Parliament of Canada — currently always a Commons MP.
struct CanadaMember: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    /// The caucus (party) name as the House reports it, e.g. "Liberal",
    /// "Conservative", "Bloc Québécois", "NDP" — a raw string rather than an
    /// enum, matching how `UKMember` keeps the UK's long party list.
    let party: String
    let chamber: CanadaChamber
    /// The federal electoral district (riding) the member represents; `nil` for
    /// senators, who sit for no elected seat.
    let constituency: String?
    /// The province or territory the member's riding is in.
    let province: String?
    /// When the member's current spell in Parliament began.
    let membershipStart: Date?
    /// The House of Commons' stable numeric identifier for this person, usable to
    /// fetch further per-member detail later.
    let parliamentID: Int

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        chamber: CanadaChamber = .commons,
        constituency: String? = nil,
        province: String? = nil,
        membershipStart: Date? = nil,
        parliamentID: Int
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.chamber = chamber
        self.constituency = constituency
        self.province = province
        self.membershipStart = membershipStart
        self.parliamentID = parliamentID
    }

    /// e.g. "MP · Edmonton Manning, Alberta (Conservative)".
    var roleDescription: String {
        var seat = constituency ?? ""
        if let province, !province.isEmpty {
            seat = seat.isEmpty ? province : "\(seat), \(province)"
        }
        if seat.isEmpty {
            return "\(chamber.memberTitle) (\(party))"
        }
        return "\(chamber.memberTitle) · \(seat) (\(party))"
    }

    /// A public link to the member's record on ourcommons.ca. The site's clean
    /// per-member profile URLs are keyed by a name slug, not the bare
    /// `parliamentID`, so this falls back to the site's name search (per the
    /// member-detail-parity to-do note).
    var publicProfileURL: URL? {
        guard var components = URLComponents(string: "https://www.ourcommons.ca/members/en/search") else {
            return nil
        }
        components.queryItems = [URLQueryItem(name: "searchText", value: name)]
        return components.url
    }
}
