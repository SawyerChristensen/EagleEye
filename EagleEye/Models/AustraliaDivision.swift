//
//  AustraliaDivision.swift
//  EagleEye
//
//  A recorded division (roll-call vote) in the Parliament of Australia, from
//  the TheyVoteForYou API's `/divisions` endpoints. The Australian equivalent
//  of `UKDivision` / `CanadaVote` / `IrelandDivision`, kept separate: a
//  division is identified by TheyVoteForYou's numeric division ID scoped to a
//  chamber sitting on a date, members are keyed by that project's numeric
//  person ID, the lobbies are simply "Aye"/"No", and only some divisions
//  concern a bill (many are on motions or amendments).
//
//  Scaffolding for the "implement Politica for Australia" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a member voted in an Australian division.
enum AustraliaVotePosition: String, Codable, Hashable {
    case aye = "Aye"
    case no = "No"
}

/// One member's recorded position in an Australian division.
struct AustraliaMemberVote: Identifiable, Codable, Hashable {
    /// The TheyVoteForYou person ID, which also keys a SwiftUI list.
    let id: Int
    /// The member's name as the division record prints it.
    let name: String
    let position: AustraliaVotePosition
}

/// A single recorded division in one chamber of the Parliament of Australia.
struct AustraliaDivision: Identifiable, Codable, Hashable {
    let id: UUID
    /// TheyVoteForYou's division identifier, unique across the dataset.
    let divisionID: Int
    /// The chamber the division was held in.
    let chamber: AustraliaChamber
    /// The question put to the chamber, e.g. "Migration Amendment Bill 2024 —
    /// Second Reading".
    let name: String
    /// The outcome as TheyVoteForYou reports it, e.g. "passed by a large
    /// majority", "not passed". `nil` when not reported.
    let outcome: String?
    let date: Date?
    let ayeCount: Int
    let noCount: Int
    /// Per-member breakdown, when a detail fetch has populated it.
    let memberVotes: [AustraliaMemberVote]

    init(
        id: UUID = UUID(),
        divisionID: Int,
        chamber: AustraliaChamber = .house,
        name: String,
        outcome: String? = nil,
        date: Date? = nil,
        ayeCount: Int,
        noCount: Int,
        memberVotes: [AustraliaMemberVote] = []
    ) {
        self.id = id
        self.divisionID = divisionID
        self.chamber = chamber
        self.name = name
        self.outcome = outcome
        self.date = date
        self.ayeCount = ayeCount
        self.noCount = noCount
        self.memberVotes = memberVotes
    }

    /// Whether the motion passed.
    var passed: Bool {
        if let outcome { return outcome.lowercased().contains("pass") && !outcome.lowercased().contains("not pass") }
        return ayeCount > noCount
    }

    /// e.g. "Aye 78 · No 62".
    var tallyDescription: String { "Aye \(ayeCount) · No \(noCount)" }
}
