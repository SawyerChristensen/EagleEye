//
//  NetherlandsVote.swift
//  EagleEye
//
//  A recorded vote in the Tweede Kamer — the Dutch equivalent of `UKDivision` /
//  `CanadaVote` / `IrelandDivision` / `GermanyVote` / `BrazilVote`, kept separate
//  for the same reasons.
//
//  The Tweede Kamer OData API models a vote as a `Besluit` (decision) that
//  carries a `StemmingsSoort` (e.g. "Met handopsteken", "Hoofdelijk") plus a
//  collection of `Stemming` rows. Most Dutch votes are cast *per party*: one
//  `Stemming` row per `Fractie`, carrying that party's seat count
//  (`FractieGrootte`) and a `Soort` of "Voor" / "Tegen" / "Niet deelgenomen".
//  A `Hoofdelijke stemming` (roll-call) instead produces one row per member
//  (`Persoon_Id` set) — modelled here too but usually empty.
//
//  Scaffolding for the "implement Politica for the Netherlands" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a party (or, in a roll-call, a member) voted on a `Besluit`.
enum NetherlandsVotePosition: String, Codable, Hashable {
    case inFavour = "Voor"
    case against = "Tegen"
    /// "Niet deelgenomen" — recorded as present but not taking part in the vote.
    case notParticipating = "Niet deelgenomen"

    /// Maps the API's `Stemming.Soort` string onto a case, tolerating
    /// spacing/casing.
    init?(apiValue raw: String?) {
        guard let raw else { return nil }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "voor": self = .inFavour
        case "tegen": self = .against
        case "niet deelgenomen", "niet deelgenomen aan de stemming": self = .notParticipating
        default: return nil
        }
    }
}

/// One party's bloc position in a Tweede Kamer vote.
struct NetherlandsFractieVote: Identifiable, Codable, Hashable {
    /// The party abbreviation, or its name when no abbreviation is given; also
    /// keys a SwiftUI list.
    let id: String
    /// The party's display name at the time of the vote (`Stemming.ActorNaam`).
    let party: String
    /// How many seats the party held for this vote (`Stemming.FractieGrootte`).
    let seats: Int
    let position: NetherlandsVotePosition
}

/// One member's position in a `Hoofdelijke stemming` (roll-call).
struct NetherlandsMemberVote: Identifiable, Codable, Hashable {
    /// The member's `Persoon` GUID, or their name when absent.
    let id: String
    let name: String
    /// The member's party at the time of the vote, when known.
    let party: String?
    let position: NetherlandsVotePosition
}

/// A single recorded vote (`Besluit`) in the Tweede Kamer.
struct NetherlandsVote: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Tweede Kamer's GUID for the decision (`Besluit.Id`).
    let besluitID: String
    /// What was decided, from `Besluit.BesluitTekst` (e.g. "Aangenomen.",
    /// "Verworpen.") — the API's short outcome sentence. Falls back to a generic
    /// label when absent.
    let subject: String
    /// The kind of vote held (`Besluit.StemmingsSoort`), e.g. "Met handopsteken",
    /// "Hoofdelijk".
    let voteKind: String?
    /// The decision category (`Besluit.BesluitSoort`), e.g. "Stemmen -
    /// aangenomen", "Stemmen - verworpen".
    let decision: String?
    /// A best-available timestamp for the vote: the plenary sitting date from the
    /// linked `Agendapunt` → `Activiteit` (`Datum`, or `Aanvangstijd`), falling
    /// back to `Besluit.GewijzigdOp` only when there is no agenda link.
    let date: Date?
    /// Seats voting in favour, summed across the party bloc rows.
    let forSeats: Int
    /// Seats voting against, summed across the party bloc rows.
    let againstSeats: Int
    /// Per-party bloc breakdown, from the `Stemming` rows. Empty on a row that
    /// only came from the `Besluit` list feed and hasn't been expanded.
    let fractieVotes: [NetherlandsFractieVote]
    /// Per-member breakdown, populated only for a `Hoofdelijke stemming`.
    let memberVotes: [NetherlandsMemberVote]

    init(
        id: UUID = UUID(),
        besluitID: String,
        subject: String,
        voteKind: String? = nil,
        decision: String? = nil,
        date: Date? = nil,
        forSeats: Int = 0,
        againstSeats: Int = 0,
        fractieVotes: [NetherlandsFractieVote] = [],
        memberVotes: [NetherlandsMemberVote] = []
    ) {
        self.id = id
        self.besluitID = besluitID
        self.subject = subject
        self.voteKind = voteKind
        self.decision = decision
        self.date = date
        self.forSeats = forSeats
        self.againstSeats = againstSeats
        self.fractieVotes = fractieVotes
        self.memberVotes = memberVotes
    }

    /// Whether the motion carried.
    var passed: Bool {
        if let decision {
            let lower = decision.lowercased()
            if lower.contains("aangenomen") || lower.contains("aanvaard") { return true }
            if lower.contains("verworpen") || lower.contains("vervallen") { return false }
        }
        let lowerSubject = subject.lowercased()
        if lowerSubject.contains("aangenomen") || lowerSubject.contains("aanvaard") { return true }
        if lowerSubject.contains("verworpen") { return false }
        return forSeats > againstSeats
    }

    /// e.g. "Voor 82 · Tegen 68".
    var tallyDescription: String {
        "Voor \(forSeats) · Tegen \(againstSeats)"
    }
}
