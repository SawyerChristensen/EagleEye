//
//  SwedenVote.swift
//  EagleEye
//
//  A recorded vote (votering) in the Riksdag — the Swedish equivalent of
//  `UKDivision` / `CanadaVote` / `IrelandDivision` / `GermanyVote` / `BrazilVote`
//  / `NetherlandsVote`, kept separate for the same reasons.
//
//  The Riksdag open-data API models votes through `/voteringlista/`. Every vote
//  is a genuine roll-call: one row per member carrying their `rost`
//  ("Ja" / "Nej" / "Avstår" / "Frånvarande"). Requesting the list with
//  `gruppering=votering_id` collapses those rows into one aggregate row per
//  vote (the four tallies, no per-member breakdown); requesting it filtered to a
//  single `votering_id` returns the full per-member roll.
//
//  Scaffolding for the "implement Politica for Sweden" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a member voted in a Riksdag votering.
enum SwedenVotePosition: String, Codable, Hashable {
    case yes = "Ja"
    case no = "Nej"
    case abstain = "Avstår"
    case absent = "Frånvarande"

    /// Maps the API's `rost` string onto a case, tolerating casing and the
    /// diacritic-free spellings that turn up in some exports.
    init?(apiValue raw: String?) {
        guard let raw else { return nil }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "ja": self = .yes
        case "nej": self = .no
        case "avstår", "avstar": self = .abstain
        case "frånvarande", "franvarande": self = .absent
        default: return nil
        }
    }
}

/// One member's position in a Riksdag votering.
struct SwedenMemberVote: Identifiable, Codable, Hashable {
    /// The member's `intressent_id`, or their name when absent.
    let id: String
    let name: String
    /// The member's party code at the time of the vote, when known.
    let party: String?
    /// The member's constituency (`valkrets`), when known.
    let constituency: String?
    let position: SwedenVotePosition
}

/// A single recorded vote (votering) in the Riksdag.
struct SwedenVote: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Riksdag's identifier for the vote (`votering_id`).
    let voteID: String
    /// The committee-report designation the vote belongs to (`beteckning`), e.g.
    /// "FiU10".
    let report: String?
    /// The point within that report the vote decided (`punkt`), e.g. "1".
    let point: String?
    /// What the vote concerned (`avser`), e.g. "sakfrågan".
    let matter: String?
    /// The riksmöte the vote belongs to (`rm`), e.g. "2025/26".
    let parliamentaryYear: String?
    /// The date of the vote (from the roll rows' `systemdatum` — a votering row
    /// has no `datum` field). `nil` on a row that came from the grouped
    /// (`gruppering=votering_id`) list, which carries only the id and tallies.
    let date: Date?
    /// Members voting "Ja".
    let yesVotes: Int
    /// Members voting "Nej".
    let noVotes: Int
    /// Members voting "Avstår" (abstaining).
    let abstainVotes: Int
    /// Members recorded "Frånvarande" (absent).
    let absentVotes: Int
    /// Per-member breakdown. Empty on a row that came from the grouped
    /// (`gruppering=votering_id`) list and hasn't had its detail fetched.
    let memberVotes: [SwedenMemberVote]

    init(
        id: UUID = UUID(),
        voteID: String,
        report: String? = nil,
        point: String? = nil,
        matter: String? = nil,
        parliamentaryYear: String? = nil,
        date: Date? = nil,
        yesVotes: Int = 0,
        noVotes: Int = 0,
        abstainVotes: Int = 0,
        absentVotes: Int = 0,
        memberVotes: [SwedenMemberVote] = []
    ) {
        self.id = id
        self.voteID = voteID
        self.report = report
        self.point = point
        self.matter = matter
        self.parliamentaryYear = parliamentaryYear
        self.date = date
        self.yesVotes = yesVotes
        self.noVotes = noVotes
        self.abstainVotes = abstainVotes
        self.absentVotes = absentVotes
        self.memberVotes = memberVotes
    }

    /// A short label for the vote, e.g. "FiU10, punkt 1".
    var designation: String {
        switch (report?.nonEmptyOrNil, point?.nonEmptyOrNil) {
        case let (report?, point?): return "\(report), punkt \(point)"
        case let (report?, nil): return report
        case let (nil, point?): return "Punkt \(point)"
        case (nil, nil): return voteID
        }
    }

    /// Whether the motion carried (more "Ja" than "Nej").
    var passed: Bool {
        yesVotes > noVotes
    }

    /// e.g. "Ja 170 · Nej 140".
    var tallyDescription: String {
        "Ja \(yesVotes) · Nej \(noVotes)"
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
