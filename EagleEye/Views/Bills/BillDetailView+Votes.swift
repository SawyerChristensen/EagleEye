//
//  BillDetailView+Votes.swift
//  EagleEye
//
//  The roll-call vote section of `BillDetailView` — the per-chamber tallies,
//  the user's own representatives surfaced on top, and the "why is there no
//  tally" fallback copy. Split out of BillDetailView.swift with no behavior
//  change.
//

import SwiftUI

extension BillDetailView {
    // MARK: - Votes

    @ViewBuilder
    var votesSection: some View {
        Text(voteSectionTitle)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)

        switch voteLoad {
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                Text("Loading vote…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        case .recorded(let tallies):
            VStack(alignment: .leading, spacing: 24) {
                let userVotes = combinedUserVotes(in: tallies)
                if !userVotes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your Representatives")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(userVotes) { vote in
                            MemberVoteRow(vote: vote, highlighted: true)
                        }
                    }
                }

                ForEach(Array(tallies.enumerated()), id: \.offset) { _, tally in
                    VStack(alignment: .leading, spacing: 10) {
                        // Label the chamber so a bill with both a House and a
                        // Senate vote reads clearly; harmless with just one.
                        Text(tally.chamber.voteHeading)
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                        VoteTallyView(tally: tally, userRepIDs: userIDs(for: tally.chamber))
                    }
                }

                if unreadableChamber != nil {
                    unreadableTallyNote
                }
            }
        case .unrecorded(let method):
            if unreadableChamber != nil {
                unreadableTallyNote
            } else {
                Text(unavailableMessage(method: method))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Stands in for a roll call the bill has but that couldn't be read. Only
    /// Senate roll calls are read from Senate.gov, which turns some networks away.
    var unreadableTallyNote: some View {
        Label {
            Text("The Senate's roll call couldn't be loaded from Senate.gov.", comment: "Bill detail: the bill has a Senate roll-call vote, but Senate.gov refused or couldn't be reached.")
        } icon: {
            Image(systemName: "exclamationmark.triangle")
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    /// "Roll Call Votes" when both chambers voted, singular otherwise.
    var voteSectionTitle: String {
        if case .recorded(let tallies) = voteLoad, tallies.count > 1 {
            return "Roll Call Votes"
        }
        return "Roll Call Vote"
    }

    /// The identity set used to surface the user's own members in a chamber's
    /// tally: Bioguide IDs for the House, state+surname keys for the Senate.
    func userIDs(for chamber: Chamber) -> Set<String> {
        chamber == .senate ? userRepMatchKeys : userRepIDs
    }

    /// The user's own votes across every recorded tally — their House
    /// representative and both senators together, House first — so all three
    /// surface in one spot instead of being split across separate per-chamber
    /// sections.
    func combinedUserVotes(in tallies: [BillVoteTally]) -> [MemberVote] {
        tallies
            .sorted { $0.chamber.rawValue < $1.chamber.rawValue } // "House" < "Senate"
            .flatMap { tally in
                tally.memberVotes
                    .filter { userIDs(for: tally.chamber).contains($0.id) }
                    .sorted { $0.name < $1.name }
            }
    }

    /// Explains *why* there's no tally. When the record names how the bill
    /// passed, say so plainly; otherwise the message differs by how far the
    /// bill has come — one that has cleared a chamber passed without a recorded
    /// vote, whereas one still in committee hasn't reached a floor vote.
    func unavailableMessage(method: PassageMethod?) -> String {
        switch method {
        case .voiceVote:
            return "Passed by voice vote — no roll-call vote was recorded."
        case .unanimousConsent:
            return "Passed by unanimous consent — no roll-call vote was recorded."
        case nil:
            switch bill.status {
            case .introduced, .inCommittee:
                return "This bill hasn't reached a recorded floor vote yet."
            case .passedHouse, .passedSenate, .toPresident, .enacted:
                return "Passed without a recorded roll-call vote."
            }
        }
    }
}
