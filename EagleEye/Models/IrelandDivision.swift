//
//  IrelandDivision.swift
//  EagleEye
//
//  A recorded division (roll-call vote) in the Oireachtas, from
//  `api.oireachtas.ie`'s `/divisions` endpoint. The Irish equivalent of
//  `UKDivision` / `CanadaVote`, kept separate: a division is identified by a
//  string vote ID scoped to a house sitting on a date, members are keyed by the
//  Oireachtas "memberCode", the lobbies are "Tá"/"Níl"/"Staon" (Yes/No/Abstain),
//  and only some divisions concern a bill (many are on motions or amendments).
//
//  Scaffolding for the "implement Politica for Ireland" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a member voted in an Oireachtas division.
enum IrelandVotePosition: String, Codable, Hashable {
    case yes = "Tá"
    case no = "Níl"
    case abstain = "Staon"
}

/// One member's recorded position in an Oireachtas division.
struct IrelandMemberVote: Identifiable, Codable, Hashable {
    /// The Oireachtas member code, which also keys a SwiftUI list.
    let id: String
    /// The member's name as the division record prints it, e.g. "Boland, Grace.".
    let name: String
    let position: IrelandVotePosition
}

/// A single recorded division in one house of the Oireachtas.
struct IrelandDivision: Identifiable, Codable, Hashable {
    let id: UUID
    /// The API's vote identifier, e.g. "vote_190" — unique within a house sitting.
    let voteID: String
    /// The house the division was held in.
    let house: IrelandHouse
    /// The number of the house term the division belongs to, e.g. "34".
    let houseNumber: String
    /// The question put to the house, e.g. "Question put: ".
    let subject: String
    /// The outcome as the house reports it, e.g. "Carried", "Lost".
    let outcome: String?
    let date: Date?
    let taCount: Int
    let nilCount: Int
    let staonCount: Int
    /// Whether the division concerned a bill (as opposed to a motion or amendment).
    let isBill: Bool
    /// Per-member breakdown. The `/divisions` list response already carries the
    /// full tally membership, so this is populated on the first fetch.
    let memberVotes: [IrelandMemberVote]

    init(
        id: UUID = UUID(),
        voteID: String,
        house: IrelandHouse = .dail,
        houseNumber: String,
        subject: String,
        outcome: String? = nil,
        date: Date? = nil,
        taCount: Int,
        nilCount: Int,
        staonCount: Int = 0,
        isBill: Bool = false,
        memberVotes: [IrelandMemberVote] = []
    ) {
        self.id = id
        self.voteID = voteID
        self.house = house
        self.houseNumber = houseNumber
        self.subject = subject
        self.outcome = outcome
        self.date = date
        self.taCount = taCount
        self.nilCount = nilCount
        self.staonCount = staonCount
        self.isBill = isBill
        self.memberVotes = memberVotes
    }

    /// Whether the motion carried.
    var passed: Bool {
        if let outcome { return outcome.lowercased().contains("carr") }
        return taCount > nilCount
    }

    /// e.g. "Tá 80 · Níl 71".
    var tallyDescription: String { "Tá \(taCount) · Níl \(nilCount)" }
}
