//
//  GermanyVote.swift
//  EagleEye
//
//  A recorded roll-call vote ("namentliche Abstimmung") in the Bundestag — the
//  German equivalent of `UKDivision` / `CanadaVote` / `IrelandDivision`, kept
//  separate for the same reasons.
//
//  ---------------------------------------------------------------------------
//  Data-source note
//  ---------------------------------------------------------------------------
//  The DIP API records that a namentliche Abstimmung *happened* (as a
//  Vorgangsposition), but it does NOT expose the per-member Ja/Nein/Enthalten
//  breakdown. That breakdown is published only as one XLSX/XML file per vote on
//  bundestag.de, with no stable machine-readable index. So — mirroring how
//  `AustraliaParliamentService` handles the missing federal bills feed —
//  `BundestagParliamentService.recentVotes(...)` throws
//  `ServiceError.votesSourceUnavailable` for now, and this model exists so the
//  eventual UI has a shape to bind to once a viable source is wired in.
//
//  Scaffolding for the "implement Politica for Germany" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a member voted in a Bundestag roll-call.
enum GermanyVotePosition: String, Codable, Hashable {
    case yes = "Ja"
    case no = "Nein"
    case abstain = "Enthalten"
    /// Recorded as present but did not vote ("nicht abgegeben").
    case notCast = "Nicht abgegeben"
}

/// One member's recorded position in a Bundestag roll-call.
struct GermanyMemberVote: Identifiable, Codable, Hashable {
    /// The member's DIP id, or their name when no id is available; also keys a
    /// SwiftUI list.
    let id: String
    let name: String
    /// The member's Fraktion at the time of the vote, when known.
    let fraktion: String?
    let position: GermanyVotePosition
}

/// A single recorded roll-call vote in the Bundestag.
struct GermanyVote: Identifiable, Codable, Hashable {
    let id: UUID
    /// A stable identifier for the vote (a DIP Vorgangsposition id, or a
    /// synthesised key), unique within an electoral term.
    let voteID: String
    /// The electoral term the vote belongs to, e.g. 21.
    let wahlperiode: Int?
    /// What was voted on, e.g. "Gesetz zur Änderung des Klimaschutzgesetzes".
    let subject: String
    /// The outcome as reported, e.g. "angenommen", "abgelehnt". `nil` when not
    /// reported — `passed` then derives from the tally.
    let outcome: String?
    let date: Date?
    let yesCount: Int
    let noCount: Int
    let abstainCount: Int
    /// Per-member breakdown. Empty until a per-member source is wired in (see
    /// the file header).
    let memberVotes: [GermanyMemberVote]

    init(
        id: UUID = UUID(),
        voteID: String,
        wahlperiode: Int? = nil,
        subject: String,
        outcome: String? = nil,
        date: Date? = nil,
        yesCount: Int = 0,
        noCount: Int = 0,
        abstainCount: Int = 0,
        memberVotes: [GermanyMemberVote] = []
    ) {
        self.id = id
        self.voteID = voteID
        self.wahlperiode = wahlperiode
        self.subject = subject
        self.outcome = outcome
        self.date = date
        self.yesCount = yesCount
        self.noCount = noCount
        self.abstainCount = abstainCount
        self.memberVotes = memberVotes
    }

    /// Whether the motion carried.
    var passed: Bool {
        if let outcome {
            let lower = outcome.lowercased()
            if lower.contains("angenommen") || lower.contains("annahme") { return true }
            if lower.contains("abgelehnt") || lower.contains("ablehnung") { return false }
        }
        return yesCount > noCount
    }

    /// e.g. "Ja 402 · Nein 201 · Enthalten 12".
    var tallyDescription: String {
        "Ja \(yesCount) · Nein \(noCount) · Enthalten \(abstainCount)"
    }
}
