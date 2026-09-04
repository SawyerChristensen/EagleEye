//
//  NorwayVote.swift
//  EagleEye
//
//  A recorded vote (votering) in the Storting — the Norwegian equivalent of
//  `UKDivision` / `CanadaVote` / `IrelandDivision` / `GermanyVote` / `BrazilVote`
//  / `NetherlandsVote` / `SwedenVote`, kept separate for the same reasons.
//
//  The Storting open-data API models votes per case: `/eksport/voteringer?sakid=…`
//  returns the aggregate rows (`sak_votering_liste`) — the tallies plus the
//  subject and whether the proposal was adopted — and
//  `/eksport/voteringsresultat?voteringid=…` returns the per-representative roll
//  (`voteringsresultat_liste`), one row per member carrying their `votering`
//  ("for" / "mot" / "ikke_tilstede"). Norway has no formal abstention: a member
//  is for, against, or not present. A vote is only a genuine roll-call when
//  `personlig_votering` is true; otherwise only the aggregate tally exists.
//
//  Scaffolding for the "implement Politica for Norway" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a member voted in a Storting votering.
enum NorwayVotePosition: String, Codable, Hashable {
    case forProposal = "for"
    case against = "mot"
    case absent = "ikke_tilstede"

    /// Maps the API's `votering` string onto a case, tolerating casing, spacing,
    /// and the hyphen/underscore spellings that turn up across endpoints.
    init?(apiValue raw: String?) {
        guard let raw else { return nil }
        let normalised = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch normalised {
        case "for": self = .forProposal
        case "mot": self = .against
        case "ikke_tilstede", "ikketilstede", "fravaerende", "fraværende": self = .absent
        default: return nil
        }
    }
}

/// One representative's position in a Storting votering.
struct NorwayMemberVote: Identifiable, Codable, Hashable {
    /// The representative's `id`, or their name when the id is absent.
    let id: String
    let name: String
    /// The member's party code at the time of the vote, when known.
    let party: String?
    /// The member's electoral district (`fylke.navn`), when known.
    let constituency: String?
    let position: NorwayVotePosition
}

/// A single recorded vote (votering) in the Storting.
struct NorwayVote: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Storting's identifier for the vote (`votering_id`), stringified.
    let voteID: String
    /// The case (`sak_id`) the vote belongs to, stringified, when reported.
    let caseID: String?
    /// What the vote concerned (`votering_tema`), when reported.
    let subject: String?
    /// The result phrased in the API's own words (`votering_resultat_type_tekst`),
    /// e.g. "Bifalt", "Ikke bifalt".
    let resultText: String?
    /// The parliamentary session the vote belongs to, e.g. "2024-2025".
    let session: String?
    /// The date/time of the vote (`dato`).
    let date: Date?
    /// Whether the proposal voted on was adopted (`vedtatt`).
    let adopted: Bool
    /// Whether the vote was a genuine roll-call recorded per representative
    /// (`personlig_votering`). When false, `memberVotes` is empty even after a
    /// detail fetch.
    let isRollCall: Bool
    /// Representatives voting "for".
    let forVotes: Int
    /// Representatives voting "mot".
    let againstVotes: Int
    /// Representatives recorded "ikke_tilstede" (absent).
    let absentVotes: Int
    /// Per-member breakdown. Empty on an aggregate row that hasn't had its
    /// `/eksport/voteringsresultat` detail fetched (or on a non-roll-call vote).
    let memberVotes: [NorwayMemberVote]

    init(
        id: UUID = UUID(),
        voteID: String,
        caseID: String? = nil,
        subject: String? = nil,
        resultText: String? = nil,
        session: String? = nil,
        date: Date? = nil,
        adopted: Bool = false,
        isRollCall: Bool = false,
        forVotes: Int = 0,
        againstVotes: Int = 0,
        absentVotes: Int = 0,
        memberVotes: [NorwayMemberVote] = []
    ) {
        self.id = id
        self.voteID = voteID
        self.caseID = caseID
        self.subject = subject
        self.resultText = resultText
        self.session = session
        self.date = date
        self.adopted = adopted
        self.isRollCall = isRollCall
        self.forVotes = forVotes
        self.againstVotes = againstVotes
        self.absentVotes = absentVotes
        self.memberVotes = memberVotes
    }

    /// A short label for the vote — its subject, else the API's result phrasing,
    /// else the bare id.
    var designation: String {
        subject?.nonEmptyOrNil ?? resultText?.nonEmptyOrNil ?? "Votering \(voteID)"
    }

    /// Whether the proposal carried. Uses the API's `vedtatt` flag, falling back
    /// to the tally when the flag is absent from a row.
    var passed: Bool {
        adopted || forVotes > againstVotes
    }

    /// e.g. "For 85 · Mot 84".
    var tallyDescription: String {
        "For \(forVotes) · Mot \(againstVotes)"
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
