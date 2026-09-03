//
//  AustraliaMember.swift
//  EagleEye
//
//  A member of the Parliament of Australia, tracked separately from
//  `Representative` — and from `UKMember` / `CanadaMember` / `IrelandMember` —
//  since the Australian roster is published through the TheyVoteForYou API
//  (`theyvoteforyou.org.au`, mySociety-lineage, the direct analogue of the
//  TheyWorkForYou dataset the UK build leans on), keyed by that project's
//  numeric person ID, carrying an Australian party name and (for MPs) a
//  Commonwealth electoral division rather than any of the Congress.gov fields
//  `Representative` is built around.
//
//  Scaffolding for the "implement Politica for Australia" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task.
//

import Foundation

/// A chamber of the Parliament of Australia. The House of Representatives is
/// directly elected from single-member electorates and drives everything the
/// app currently needs; the Senate is elected statewide by proportional
/// representation and is kept here only so a member can say which chamber it
/// sits in.
enum AustraliaChamber: String, Codable, Hashable {
    case house
    case senate

    /// The `house` query value the TheyVoteForYou API expects for this chamber.
    var apiCode: String {
        switch self {
        case .house: "representatives"
        case .senate: "senate"
        }
    }

    /// e.g. "House of Representatives".
    var displayName: String {
        switch self {
        case .house: "House of Representatives"
        case .senate: "Senate"
        }
    }

    /// The title a member of this chamber holds ("MP" or "Senator").
    var memberTitle: String {
        switch self {
        case .house: "MP"
        case .senate: "Senator"
        }
    }

    /// Maps the API's `house` strings ("representatives" / "senate") onto the
    /// enum, defaulting to the House of Representatives.
    init(code: String?) {
        self = code?.lowercased().contains("senate") == true ? .senate : .house
    }
}

/// A sitting member of the Parliament of Australia — a House MP or a Senator.
struct AustraliaMember: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    /// The party name as TheyVoteForYou reports it, e.g. "Australian Labor
    /// Party", "Liberal Party", "The Greens", "Independent" — a raw string
    /// rather than an enum, matching how `UKMember` / `CanadaMember` /
    /// `IrelandMember` keep their party lists.
    let party: String
    let chamber: AustraliaChamber
    /// The Commonwealth electoral division ("electorate") the member represents;
    /// `nil` for senators, who are elected statewide.
    let electorate: String?
    /// The state or territory the member sits for (always present for senators,
    /// often present for MPs).
    let state: String?
    /// TheyVoteForYou's stable numeric identifier for this person, usable to
    /// fetch further per-member detail later.
    let personID: Int

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        chamber: AustraliaChamber = .house,
        electorate: String? = nil,
        state: String? = nil,
        personID: Int
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.chamber = chamber
        self.electorate = electorate
        self.state = state
        self.personID = personID
    }

    /// e.g. "MP · Warringah, NSW (Independent)" or "Senator · VIC (The Greens)".
    var roleDescription: String {
        let place = [electorate, state].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: ", ")
        if place.isEmpty {
            return "\(chamber.memberTitle) (\(party))"
        }
        return "\(chamber.memberTitle) · \(place) (\(party))"
    }

    /// The member's profile on TheyVoteForYou — the source backing this model —
    /// keyed by the same numeric `personID`.
    var publicProfileURL: URL? {
        URL(string: "https://theyvoteforyou.org.au/people/\(personID)")
    }
}
