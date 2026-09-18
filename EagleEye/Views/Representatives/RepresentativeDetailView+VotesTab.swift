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
            totalStances: stancesStore.records.count
        )
    }

    /// The member's recent floor votes. Each row shows the measure's full title
    /// (as it appears in the home feed) and, when the bill can be resolved, links
    /// to the same detail screen the feed opens.
    var votingHistorySection: some View {
        ProfileSection(title: "Voting History", systemImage: "checklist") {
            if member.keyVotes.isEmpty {
                if isEnriching {
                    loadingNote
                } else {
                    EmptyNote("No recent votes on record.")
                }
            } else {
                VStack(spacing: 14) {
                    ForEach(member.keyVotes, id: \.self) { vote in
                        VoteRow(vote: vote)
                    }
                }
            }
        }
    }
}
