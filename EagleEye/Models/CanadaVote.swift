//
//  CanadaVote.swift
//  EagleEye
//
//  A recorded division (roll-call vote) in the Canadian House of Commons, from
//  the ourcommons.ca vote XML exports. The Canadian equivalent of `UKDivision` /
//  `BillVoteTally`, kept separate: a division is identified by a number scoped to
//  a parliament + session, members are keyed by a House "PersonId", the lobbies
//  are "Yea"/"Nay"/"Paired", and a division is only loosely tied to a bill (many
//  are on motions or Government Business items).
//
//  Scaffolding for the "implement Politica for Canada" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a member voted in a Commons division.
enum CanadaVotePosition: String, Codable, Hashable {
    case yea = "Yea"
    case nay = "Nay"
    case paired = "Paired"

    /// Builds a position from the export's `VoteValueName` string, defaulting to
    /// `.paired` for anything unrecognized (abstentions, "Didn't Vote").
    init(name: String?) {
        switch name?.lowercased() {
        case "yea": self = .yea
        case "nay": self = .nay
        default: self = .paired
        }
    }
}

/// One member's recorded position in a Commons division.
struct CanadaMemberVote: Identifiable, Codable, Hashable {
    /// The House's numeric member ID, as a string so it can key a SwiftUI list.
    let id: String
    let name: String
    let party: String
    let constituency: String?
    let position: CanadaVotePosition
}

/// A single recorded division in the Canadian House of Commons.
struct CanadaVote: Identifiable, Codable, Hashable {
    let id: UUID
    /// The division number, unique within its parliament + session.
    let number: Int
    let parliamentNumber: Int
    let sessionNumber: Int
    /// The question put to the House, e.g. "3rd reading and adoption of Bill
    /// C-30, An Act to implement certain provisions of the spring economic
    /// update tabled in Parliament on April 28, 2026".
    let subject: String
    /// The outcome as the House reports it, e.g. "Agreed To", "Negatived".
    let result: String?
    let date: Date?
    let yeas: Int
    let nays: Int
    let paired: Int
    /// The number code of the bill this division concerned, when it concerned
    /// one (e.g. "C-30").
    let relatedBillNumber: String?
    /// Per-member breakdown; empty until `voteDetail(...)` fills it in.
    let memberVotes: [CanadaMemberVote]

    init(
        id: UUID = UUID(),
        number: Int,
        parliamentNumber: Int,
        sessionNumber: Int,
        subject: String,
        result: String? = nil,
        date: Date? = nil,
        yeas: Int,
        nays: Int,
        paired: Int = 0,
        relatedBillNumber: String? = nil,
        memberVotes: [CanadaMemberVote] = []
    ) {
        self.id = id
        self.number = number
        self.parliamentNumber = parliamentNumber
        self.sessionNumber = sessionNumber
        self.subject = subject
        self.result = result
        self.date = date
        self.yeas = yeas
        self.nays = nays
        self.paired = paired
        self.relatedBillNumber = relatedBillNumber
        self.memberVotes = memberVotes
    }

    /// Whether the motion carried.
    var passed: Bool {
        if let result { return result.lowercased().contains("agreed") }
        return yeas > nays
    }

    /// e.g. "Yeas 166 · Nays 159".
    var tallyDescription: String { "Yeas \(yeas) · Nays \(nays)" }
}
