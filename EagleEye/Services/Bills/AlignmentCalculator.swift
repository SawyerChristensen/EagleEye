//
//  AlignmentCalculator.swift
//  EagleEye
//
//  Scores how often a member of Congress voted the way the user would have,
//  by pairing the user's stances (`StancesStore`) with that member's recorded
//  positions on the same bills.
//
//  Only passage-level votes are ever compared. A member's `keyVotes` are already
//  filtered to significant questions (see `CongressService.isSignificant`); a
//  bill's cached tally is merely the chamber's *latest* roll call, so
//  `position(of:in:)` applies the same filter to it. Procedural votes — where a
//  "Yea" can mean the opposite of supporting the bill — are never scored.
//

import Foundation

/// How one of the user's stances lined up with a member's vote on that bill.
struct AlignmentComparison: Identifiable, Hashable {
    enum Outcome: Hashable {
        /// The member voted the way the user would have.
        case agreed
        /// The member voted against the user's stance.
        case disagreed
        /// The member was present or didn't vote, so there's no side to compare.
        case noPosition
    }

    let record: StanceRecord
    let position: VotePosition
    let outcome: Outcome

    var id: String { record.billKey }
}

/// A member's alignment with the user across every bill both have a position on.
struct AlignmentScore: Hashable {
    /// Newest stance first.
    let comparisons: [AlignmentComparison]

    var agreed: Int { comparisons.filter { $0.outcome == .agreed }.count }
    var disagreed: Int { comparisons.filter { $0.outcome == .disagreed }.count }
    /// Votes where the member took a side, i.e. the denominator of `percent`.
    var decided: Int { agreed + disagreed }

    /// Share of decided votes where the member agreed with the user, 0–100.
    /// `nil` until there's at least one decided vote to score.
    var percent: Int? {
        guard decided > 0 else { return nil }
        return Int((Double(agreed) / Double(decided) * 100).rounded())
    }

    /// Too few data points for the percentage to mean much on its own; the UI
    /// says so rather than presenting "100%" off a single vote as a verdict.
    var isPreliminary: Bool { decided < AlignmentCalculator.minimumMeaningfulVotes }
}

enum AlignmentCalculator {
    /// Below this many decided votes a score is flagged as preliminary.
    static let minimumMeaningfulVotes = 3

    /// Builds the member's score from every stance that can be matched to one
    /// of their recorded votes. `cachedOutcome` looks up a bill's cached passage
    /// tally (injected so tests don't need `BillDetailCache`/UserDefaults).
    static func score(
        for representative: Representative,
        stances: [StanceRecord],
        cachedOutcome: (StanceRecord) -> BillVoteOutcome? = { record in
            BillDetailCache.cachedVoteOutcome(
                congress: record.congress, type: record.billType, number: record.billNumber
            )
        }
    ) -> AlignmentScore {
        let votesByKey = Dictionary(
            representative.keyVotes.compactMap { vote in
                normalizedKey(congress: vote.congress, type: vote.type, number: vote.number)
                    .map { ($0, vote.position) }
            },
            // `keyVotes` is newest first; keep the most recent vote on a measure.
            uniquingKeysWith: { first, _ in first }
        )

        let comparisons = stances
            .sorted { $0.date > $1.date }
            .compactMap { record -> AlignmentComparison? in
                let key = normalizedKey(
                    congress: record.congress, type: record.billType, number: record.billNumber
                )
                let position = key.flatMap { votesByKey[$0] }
                    ?? cachedOutcome(record).flatMap { self.position(of: representative, in: $0) }
                guard let position else { return nil }
                return AlignmentComparison(
                    record: record,
                    position: position,
                    outcome: outcome(stance: record.stance, position: position)
                )
            }
        return AlignmentScore(comparisons: comparisons)
    }

    static func outcome(stance: BillStance, position: VotePosition) -> AlignmentComparison.Outcome {
        switch position {
        case .yea, .nay:
            position == stance.matchingPosition ? .agreed : .disagreed
        case .present, .notVoting:
            .noPosition
        }
    }

    /// The member's position in a bill's recorded tallies, if they voted in one.
    /// House rows are matched on Bioguide ID; Senate rows carry LIS IDs, so
    /// senators are matched on the same state+surname key the bill screen uses.
    static func position(of representative: Representative, in outcome: BillVoteOutcome) -> VotePosition? {
        // An incomplete outcome's tallies are still sound, as far as they go.
        let tallies = outcome.tallies
        let chamber: Chamber = representative.office == .senator ? .senate : .house
        let matchKey = MemberVote.matchKey(
            state: representative.state,
            lastName: MemberVote.lastName(fromDisplayName: representative.name)
        )
        // Passage questions only. The cached tally is the chamber's *latest*
        // roll call, which may be procedural (a motion to table, cloture).
        for tally in tallies where tally.chamber == chamber && CongressService.isSignificant(question: tally.question) {
            let match = tally.memberVotes.first { vote in
                if chamber == .house, let bioguideID = representative.bioguideID {
                    return vote.id == bioguideID
                }
                return vote.id == matchKey
            }
            if let match { return match.position }
        }
        return nil
    }

    /// A case-insensitive bill key, since vote records and feed bills don't
    /// always agree on the measure type's casing ("hr" vs "HR").
    static func normalizedKey(congress: Int?, type: String?, number: String?) -> String? {
        guard let congress, let type, !type.isEmpty, let number, !number.isEmpty else { return nil }
        return "\(congress)-\(type.uppercased())-\(number)"
    }
}
