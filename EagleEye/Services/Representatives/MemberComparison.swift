//
//  MemberComparison.swift
//  EagleEye
//
//  Lines two members of Congress up against each other: the passage votes they
//  both cast on the same measures, and how often they landed on the same side.
//  Matching is by bill, not by roll call, so a senator and a House member are
//  comparable on any bill that reached a recorded vote in both chambers.
//

import Foundation

/// One measure both members have a recorded passage vote on.
struct SharedVote: Identifiable, Hashable {
    let billTitle: String
    let reference: LegislationRef?
    let date: Date
    let first: VotePosition
    let second: VotePosition

    var id: String { "\(billTitle)|\(date.timeIntervalSince1970)" }

    /// Both took a side (Yea/Nay), so the vote says something about agreement.
    var bothDecided: Bool {
        MemberComparison.isDecided(first) && MemberComparison.isDecided(second)
    }

    var agreed: Bool { bothDecided && first == second }
}

struct MemberComparison: Hashable {
    /// Newest first.
    let sharedVotes: [SharedVote]

    init(_ first: Representative, _ second: Representative) {
        let secondByKey = Dictionary(
            second.keyVotes.compactMap { vote in
                AlignmentCalculator.normalizedKey(congress: vote.congress, type: vote.type, number: vote.number)
                    .map { ($0, vote) }
            },
            // `keyVotes` is newest first; keep each measure's most recent vote.
            uniquingKeysWith: { newest, _ in newest }
        )

        var seen = Set<String>()
        sharedVotes = first.keyVotes.compactMap { vote -> SharedVote? in
            guard let key = AlignmentCalculator.normalizedKey(congress: vote.congress, type: vote.type, number: vote.number),
                  let other = secondByKey[key],
                  seen.insert(key).inserted else { return nil }
            return SharedVote(
                billTitle: vote.billTitle,
                reference: vote.legislationRef,
                date: max(vote.date, other.date),
                first: vote.position,
                second: other.position
            )
        }
        .sorted { $0.date > $1.date }
    }

    static func isDecided(_ position: VotePosition) -> Bool {
        position == .yea || position == .nay
    }

    /// Shared votes where both members took a side.
    var decided: [SharedVote] { sharedVotes.filter(\.bothDecided) }
    var agreedCount: Int { decided.filter(\.agreed).count }
    /// Shared votes where they took opposite sides.
    var splits: [SharedVote] { decided.filter { !$0.agreed } }

    /// Share of decided shared votes where they voted the same way, 0–100.
    /// `nil` when they have no such vote in common.
    var agreementPercent: Int? {
        guard !decided.isEmpty else { return nil }
        return Int((Double(agreedCount) / Double(decided.count) * 100).rounded())
    }
}
