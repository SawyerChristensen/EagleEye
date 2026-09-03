//
//  UKDivision.swift
//  EagleEye
//
//  A recorded division (roll-call vote) in the House of Commons, from
//  `commonsvotes-api.parliament.uk`. The Westminster equivalent of `BillVoteTally`
//  / `MemberVote`, but kept separate: a division is not tied to a bill the way a
//  Congress.gov roll call is (many divisions are on motions, amendments, or
//  procedural questions), members are keyed by Parliament member ID rather than
//  Bioguide, and the lobbies are "Aye"/"No" rather than "Yea"/"Nay".
//
//  Scaffolding for the "implement Politica for the United Kingdom" expansion
//  (see `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// Which lobby a member walked through in a Commons division.
enum UKDivisionLobby: String, Codable, Hashable {
    case aye = "Aye"
    case no = "No"
}

/// One member's recorded position in a Commons division.
struct UKMemberVote: Identifiable, Codable, Hashable {
    /// Parliament's numeric member ID, as a string so it can key a SwiftUI list.
    let id: String
    let name: String
    let party: String
    let lobby: UKDivisionLobby
}

/// A single recorded division in the House of Commons.
struct UKDivision: Identifiable, Codable, Hashable {
    let id: UUID
    /// The question put to the House, e.g.
    /// "Renters (Reform) Bill: Report Stage — New Clause 30".
    let title: String
    let date: Date?
    let ayeCount: Int
    let noCount: Int
    /// Per-member breakdown; empty until `divisionDetail(id:)` fills it in.
    let memberVotes: [UKMemberVote]
    /// Parliament's stable numeric identifier for the division.
    let parliamentID: Int

    init(
        id: UUID = UUID(),
        title: String,
        date: Date? = nil,
        ayeCount: Int,
        noCount: Int,
        memberVotes: [UKMemberVote] = [],
        parliamentID: Int
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.ayeCount = ayeCount
        self.noCount = noCount
        self.memberVotes = memberVotes
        self.parliamentID = parliamentID
    }

    /// Whether the ayes carried the division.
    var passed: Bool { ayeCount > noCount }

    /// e.g. "Ayes 289 · Noes 268".
    var tallyDescription: String { "Ayes \(ayeCount) · Noes \(noCount)" }
}
