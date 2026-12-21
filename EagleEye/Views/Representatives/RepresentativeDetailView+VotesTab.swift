//
//  RepresentativeDetailView+VotesTab.swift
//  EagleEye
//
//  The Votes tab's single section — the member's recent floor votes. Split out
//  of RepresentativeDetailView.swift with no behavior change.
//

import SwiftUI

extension RepresentativeDetailView {
    // MARK: - Votes tab

    /// How often this member voted the way the user would have, scored from
    /// the stances they've taken on bills (see `AlignmentCalculator`).
    var alignmentSection: some View {
        AlignmentSection(
            memberName: member.name,
            score: AlignmentCalculator.score(for: member, stances: stancesStore.sortedRecords),
            totalStances: stancesStore.records.count,
            votesUnavailable: member.voteLoadFailure != nil && member.keyVotes.isEmpty
        )
    }

    /// The member's recent floor votes. Each row shows the measure's full title
    /// (as it appears in the home feed) and, when the bill can be resolved, links
    /// to the same detail screen the feed opens. Votes that couldn't be loaded
    /// say so, and why, rather than reading as a member who hasn't voted.
    var votingHistorySection: some View {
        ProfileSection(title: "Voting History", systemImage: "checklist") {
            if member.keyVotes.isEmpty {
                if isEnriching {
                    loadingNote
                } else if let failure = member.voteLoadFailure {
                    EmptyNote(failure.explanation)
                } else {
                    EmptyNote("No recent votes on record.")
                }
            } else {
                VStack(spacing: 14) {
                    if member.voteLoadFailure != nil {
                        Label {
                            Text("Couldn't refresh from Senate.gov — these are the votes loaded earlier.", comment: "Note above a senator's voting history when the latest refresh failed and older votes are shown.")
                        } icon: {
                            Image(systemName: "exclamationmark.triangle")
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(member.keyVotes, id: \.self) { vote in
                        VoteRow(vote: vote)
                    }
                }
            }
        }
    }
}

extension VoteLoadFailure {
    /// Why a senator's voting history is empty, for the profile's Votes tab.
    /// Only senators' votes are read from Senate.gov, the one source that
    /// reports these failures.
    var explanation: String {
        switch self {
        case .refused:
            String(localized: "Senate.gov turned away the request for this senator's votes. It blocks some networks, including many outside the United States.", comment: "Shown in place of a senator's voting history when Senate.gov refused the app's request (HTTP 403).")
        case .unreachable:
            String(localized: "Senate.gov couldn't be reached, so this senator's votes can't be shown right now.", comment: "Shown in place of a senator's voting history when Senate.gov couldn't be reached.")
        }
    }
}
