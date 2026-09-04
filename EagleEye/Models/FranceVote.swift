//
//  FranceVote.swift
//  EagleEye
//
//  A recorded vote (scrutin public) in the Assemblée nationale — the French
//  equivalent of `UKDivision` / `CanadaVote` / `IrelandDivision` / `GermanyVote`
//  / `BrazilVote` / `NetherlandsVote` / `SwedenVote` / `NorwayVote`, kept
//  separate for the same reasons.
//
//  `nosdeputes.fr` models votes through `/votes/json` (the aggregate list — the
//  four tallies plus the subject and `sort`) and `/scrutin/{numero}/json` (the
//  per-deputy roll, grouped under `votes` into `pour` / `contre` / `abstention`
//  / `nonvotant` buckets). Unlike Norway, France records a formal abstention, so
//  `FranceVotePosition` carries four cases: `pour`, `contre`, `abstention`, and
//  `nonvotant` (a member who did not take part).
//
//  Scaffolding for the "implement Politica for France" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a deputy voted in an Assemblée nationale scrutin.
enum FranceVotePosition: String, Codable, Hashable {
    case pour
    case contre
    case abstention
    case nonvotant

    /// Maps the API's position string onto a case, tolerating casing, spacing,
    /// accents, and the "non-votant" / "non votant" spellings.
    init?(apiValue raw: String?) {
        guard let raw else { return nil }
        let normalised = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "é", with: "e")
        switch normalised {
        case "pour": self = .pour
        case "contre": self = .contre
        case "abstention", "abstentions": self = .abstention
        case "nonvotant", "nonvotants", "absent", "absents": self = .nonvotant
        default: return nil
        }
    }
}

/// One deputy's position in an Assemblée nationale scrutin.
struct FranceMemberVote: Identifiable, Codable, Hashable {
    /// The deputy's `slug` or numeric id, or their name when neither is present.
    let id: String
    let name: String
    /// The member's parliamentary-group code at the time of the vote, when known.
    let party: String?
    /// The member's constituency label, when known.
    let constituency: String?
    let position: FranceVotePosition
}

/// A single recorded vote (scrutin public) in the Assemblée nationale.
struct FranceVote: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Assemblée's sequential number for the scrutin (`numero`), stringified.
    let voteID: String
    /// What the vote concerned (`titre` / `sujet`), when reported.
    let subject: String?
    /// The outcome phrased in the API's own words (`sort`), e.g. "adopté",
    /// "rejeté".
    let resultText: String?
    /// The type of vote (`type_vote`), e.g. "scrutin public ordinaire",
    /// "scrutin public solennel", when reported.
    let voteType: String?
    /// Who requested the scrutin (`demandeur`), when reported.
    let requestedBy: String?
    /// The date of the vote (`date`).
    let date: Date?
    /// Whether the motion was adopted (derived from `sort` / the tally).
    let adopted: Bool
    /// Deputies voting "pour".
    let forVotes: Int
    /// Deputies voting "contre".
    let againstVotes: Int
    /// Deputies recorded "abstention".
    let abstainVotes: Int
    /// Deputies recorded "non-votant" (did not take part).
    let nonVotingVotes: Int
    /// Per-member breakdown. Empty on an aggregate `/votes/json` row that hasn't
    /// had its `/scrutin/{numero}/json` detail fetched.
    let memberVotes: [FranceMemberVote]

    init(
        id: UUID = UUID(),
        voteID: String,
        subject: String? = nil,
        resultText: String? = nil,
        voteType: String? = nil,
        requestedBy: String? = nil,
        date: Date? = nil,
        adopted: Bool = false,
        forVotes: Int = 0,
        againstVotes: Int = 0,
        abstainVotes: Int = 0,
        nonVotingVotes: Int = 0,
        memberVotes: [FranceMemberVote] = []
    ) {
        self.id = id
        self.voteID = voteID
        self.subject = subject
        self.resultText = resultText
        self.voteType = voteType
        self.requestedBy = requestedBy
        self.date = date
        self.adopted = adopted
        self.forVotes = forVotes
        self.againstVotes = againstVotes
        self.abstainVotes = abstainVotes
        self.nonVotingVotes = nonVotingVotes
        self.memberVotes = memberVotes
    }

    /// A short label for the vote — its subject, else the API's outcome wording,
    /// else the bare number.
    var designation: String {
        subject?.nonEmptyOrNil ?? resultText?.nonEmptyOrNil ?? "Scrutin \(voteID)"
    }

    /// Whether the motion carried. Uses the `sort` wording when present, falling
    /// back to the tally.
    var passed: Bool {
        adopted || forVotes > againstVotes
    }

    /// e.g. "Pour 289 · Contre 245".
    var tallyDescription: String {
        "Pour \(forVotes) · Contre \(againstVotes)"
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
