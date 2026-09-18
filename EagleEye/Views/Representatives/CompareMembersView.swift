//
//  CompareMembersView.swift
//  EagleEye
//
//  "Compare" — two of the user's members of Congress side by side: how often
//  each votes the user's way, their recent participation, committees,
//  sponsored bills and top funder, then how often the two of them vote
//  together and where they split. Reached from Your Scorecard and from a
//  member's profile menu. Limited to the user's delegation, whose profiles are
//  already fully loaded.
//

import SwiftUI

/// Navigation value for pushing the comparison. `leadingID` preselects the
/// left-hand member (e.g. the profile it was opened from).
struct CompareDestination: Hashable {
    var leadingKey: String?
}

extension Representative {
    /// An identity that survives a delegation refresh. `id` doesn't: it's a
    /// fresh UUID every time the delegation is rebuilt from the API, which
    /// happens silently seconds after launch.
    var comparisonKey: String { bioguideID ?? "\(state)|\(name)" }
}

struct CompareMembersView: View {
    let representatives: [Representative]

    @Environment(StancesStore.self) private var stancesStore
    @State private var firstID: String?
    @State private var secondID: String?

    init(representatives: [Representative], leadingKey: String? = nil) {
        self.representatives = representatives
        let first = representatives.first { $0.comparisonKey == leadingKey } ?? representatives.first
        _firstID = State(initialValue: first?.comparisonKey)
        _secondID = State(initialValue: representatives.first { $0.comparisonKey != first?.comparisonKey }?.comparisonKey)
    }

    private var first: Representative? { representatives.first { $0.comparisonKey == firstID } }
    private var second: Representative? { representatives.first { $0.comparisonKey == secondID } }

    var body: some View {
        ScrollView {
            if let first, let second {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        memberHeader(first, selection: $firstID, excluding: secondID)
                        memberHeader(second, selection: $secondID, excluding: firstID)
                    }

                    statsCard(first, second)
                    togetherCard(first, second)
                }
                .padding()
                .readableContentWidth()
            } else {
                ContentUnavailableView(
                    "Nothing to Compare",
                    systemImage: "person.2.slash",
                    description: Text("Comparing needs at least two members in your delegation.")
                )
                .padding(.top, 40)
            }
        }
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Header

    private func memberHeader(_ member: Representative, selection: Binding<String?>, excluding other: String?) -> some View {
        VStack(spacing: 8) {
            RepresentativePortrait(representative: member, size: 84, style: .shadow)

            // Only worth a picker when there's someone else to switch to.
            let choices = representatives.filter { $0.comparisonKey != other }
            if choices.count > 1 {
                Menu {
                    Picker("Member", selection: selection) {
                        ForEach(choices) { choice in
                            Text(choice.name).tag(Optional(choice.comparisonKey))
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(member.name)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(.primary)
                }
            } else {
                Text(member.name)
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }

            Text(member.roleDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Stats

    private func statsCard(_ first: Representative, _ second: Representative) -> some View {
        let stances = stancesStore.sortedRecords
        let scores = (AlignmentCalculator.score(for: first, stances: stances),
                      AlignmentCalculator.score(for: second, stances: stances))
        let records = (VotingRecordSummary(votes: first.keyVotes), VotingRecordSummary(votes: second.keyVotes))

        // Each row is one VoiceOver stop that names both members with their
        // values; read piecemeal, "100%, Participation, 100%" says nothing
        // about whose number is whose (and the rings aren't readable at all).
        func spoken(_ title: String, _ firstValue: String?, _ secondValue: String?) -> String {
            let none = String(localized: "not available", comment: "VoiceOver: a comparison value that has no data.")
            return "\(title). \(first.name): \(firstValue ?? none). \(second.name): \(secondValue ?? none)."
        }
        func percentSpoken(_ percent: Int?) -> String? {
            percent.map { String(localized: "\($0) percent", comment: "VoiceOver: a whole-number percentage.") }
        }
        func yearsSpoken(_ member: Representative) -> String {
            let years = Calendar.current.dateComponents([.year], from: member.tenureStart, to: Date()).year ?? 0
            return String(localized: "\(years) years", comment: "VoiceOver: years in office.")
        }

        let votesTitle = String(localized: "Votes your way")
        let participationTitle = String(localized: "Participation")
        let tenureTitle = String(localized: "In office")
        let committeesTitle = String(localized: "Committees")
        let sponsoredTitle = String(localized: "Bills sponsored")
        let funderTitle = String(localized: "Top PAC funder")

        return VStack(spacing: 0) {
            CompareRow(title: votesTitle, spoken: spoken(votesTitle, percentSpoken(scores.0.percent), percentSpoken(scores.1.percent))) {
                AlignmentRing(percent: scores.0.percent, diameter: 48, lineWidth: 5)
            } trailing: {
                AlignmentRing(percent: scores.1.percent, diameter: 48, lineWidth: 5)
            }
            Divider()
            CompareRow(title: participationTitle, spoken: spoken(participationTitle, percentSpoken(records.0.participationPercent), percentSpoken(records.1.participationPercent))) {
                CompareValue(percent: records.0.participationPercent)
            } trailing: {
                CompareValue(percent: records.1.participationPercent)
            }
            Divider()
            CompareRow(title: tenureTitle, spoken: spoken(tenureTitle, yearsSpoken(first), yearsSpoken(second))) {
                CompareValue(text: yearsInOffice(first))
            } trailing: {
                CompareValue(text: yearsInOffice(second))
            }
            Divider()
            CompareRow(title: committeesTitle, spoken: spoken(committeesTitle, first.committees.count.formatted(), second.committees.count.formatted())) {
                CompareValue(number: first.committees.count)
            } trailing: {
                CompareValue(number: second.committees.count)
            }
            Divider()
            CompareRow(title: sponsoredTitle, spoken: spoken(sponsoredTitle, first.sponsoredBills.count.formatted(), second.sponsoredBills.count.formatted())) {
                CompareValue(number: first.sponsoredBills.count)
            } trailing: {
                CompareValue(number: second.sponsoredBills.count)
            }
            if first.funders.first != nil || second.funders.first != nil {
                Divider()
                CompareRow(title: funderTitle, spoken: spoken(funderTitle, first.funders.first?.name, second.funders.first?.name)) {
                    CompareValue(text: first.funders.first?.name, isProse: true)
                } trailing: {
                    CompareValue(text: second.funders.first?.name, isProse: true)
                }
            }
        }
        .padding(.horizontal)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 16))
    }

    private func yearsInOffice(_ member: Representative) -> String {
        let years = Calendar.current.dateComponents([.year], from: member.tenureStart, to: Date()).year ?? 0
        return String(localized: "\(years) yr", comment: "Compact years-in-office value in the member comparison, e.g. “14 yr”.")
    }

    // MARK: - Voting together

    @ViewBuilder
    private func togetherCard(_ first: Representative, _ second: Representative) -> some View {
        let comparison = MemberComparison(first, second)
        ProfileSection(title: "Voting Together", systemImage: "arrow.triangle.merge") {
            if let percent = comparison.agreementPercent {
                HStack(spacing: 16) {
                    AlignmentRing(percent: percent)
                    Text("Voted the same way on \(comparison.agreedCount) of the \(comparison.decided.count) recent bills both took a side on.")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)

                if !comparison.splits.isEmpty {
                    Divider()
                    Text("Where They Split")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 12) {
                        ForEach(comparison.splits) { vote in
                            SplitVoteRow(vote: vote, firstName: first.name, secondName: second.name)
                        }
                    }
                }
            } else {
                EmptyNote(String(localized: "These two haven't both cast a recorded vote on the same recent bill. That's common across chambers, since most bills only reach a roll call in one.", comment: "Empty state of the ‘Voting Together’ card when two members share no comparable votes."))
            }
        }
    }
}

// MARK: - Pieces

/// A centered label with one value either side of it.
private struct CompareRow<Leading: View, Trailing: View>: View {
    let title: String
    /// The whole row as one sentence for VoiceOver, naming both members.
    let spoken: String
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // The narrow middle column hyphenates every label at these
                // sizes ("Partici-pation"), so the label moves above the pair.
                VStack(spacing: 6) {
                    label
                    HStack(spacing: 8) {
                        leading.frame(maxWidth: .infinity)
                        trailing.frame(maxWidth: .infinity)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    leading.frame(maxWidth: .infinity)
                    label.frame(width: 92)
                    trailing.frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var label: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}

/// A single comparison value; an en dash when there's nothing to show.
private struct CompareValue: View {
    private let text: String?
    private let isProse: Bool

    init(text: String?, isProse: Bool = false) {
        self.text = text
        self.isProse = isProse
    }

    init(number: Int) {
        text = number.formatted()
        isProse = false
    }

    init(percent: Int?) {
        text = percent.map { ($0.formatted(.number)) + "%" }
        isProse = false
    }

    var body: some View {
        Text(text ?? "–")
            .font(isProse ? .caption : .system(.title3, design: .rounded, weight: .semibold))
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .foregroundStyle(text == nil ? .secondary : .primary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A bill the two members took opposite sides on.
private struct SplitVoteRow: View {
    let vote: SharedVote
    let firstName: String
    let secondName: String

    var body: some View {
        if let reference = vote.reference {
            NavigationLink(value: reference) { content(showChevron: true) }
                .buttonStyle(.plain)
        } else {
            content(showChevron: false)
        }
    }

    private func content(showChevron: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PositionPill(position: vote.first)
            Text(vote.billTitle.components(separatedBy: " — ").first ?? vote.billTitle)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            PositionPill(position: vote.second)
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        // Verbatim: it's only names and already-localized values joined by
        // punctuation, so there is nothing here for a translator to translate.
        .accessibilityLabel(Text(verbatim: "\(vote.billTitle). \(firstName): \(vote.first.localizedName). \(secondName): \(vote.second.localizedName)."))
    }
}

private struct PositionPill: View {
    let position: VotePosition

    private var color: Color {
        switch position {
        case .yea: .green
        case .nay: .red
        case .present: .orange
        case .notVoting: .secondary
        }
    }

    var body: some View {
        Text(position.localizedName)
            .font(.caption2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15), in: .capsule)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        CompareMembersView(representatives: SampleData.representatives)
    }
    .environment(StancesStore())
}
#endif
