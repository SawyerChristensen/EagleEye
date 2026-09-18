//
//  HomeBriefingView.swift
//  EagleEye
//
//  The personalized strip at the top of the U.S. home feed: a countdown to the
//  next federal election when one is close, and the most recent floor votes
//  cast by the user's own members of Congress. Everything here is derived from
//  data the app already holds — the delegation's `keyVotes` and the curated
//  `ElectionDirectory` — so it costs no extra network requests.
//

import SwiftUI

/// One of the user's members' recent votes, flattened for the briefing strip.
struct BriefingVote: Identifiable, Hashable {
    let representative: Representative
    let vote: VoteRecord

    var id: String {
        "\(representative.id)|\(vote.billTitle)|\(vote.date.timeIntervalSince1970)"
    }

    /// The delegation's votes merged newest first, capped at `limit`. Each
    /// member contributes at most `perMember` — the House votes far more often
    /// than the Senate, so without it a House member's votes crowd both
    /// senators out of the strip entirely.
    static func latest(from representatives: [Representative], limit: Int = 9, perMember: Int = 3) -> [BriefingVote] {
        representatives
            .flatMap { rep in
                rep.keyVotes
                    .sorted { $0.date > $1.date }
                    .prefix(perMember)
                    .map { BriefingVote(representative: rep, vote: $0) }
            }
            .sorted { $0.vote.date > $1.vote.date }
            .prefix(limit)
            .map { $0 }
    }
}

struct HomeBriefingView: View {
    let representatives: [Representative]
    /// Injectable so previews and tests can pin "today".
    var now: Date = Date()

    /// An election only earns a card once it's this close.
    static let electionHorizonDays = 120

    private var upcomingElection: (election: Election, days: Int)? {
        guard let election = ElectionDirectory.nextElection(forCountryID: "USA", on: now) else { return nil }
        let days = ElectionDirectory.daysUntil(election, from: now)
        return days <= Self.electionHorizonDays ? (election, days) : nil
    }

    private var votes: [BriefingVote] { BriefingVote.latest(from: representatives) }

    /// Optional so previews without the store still render.
    @Environment(StancesStore.self) private var stancesStore: StancesStore?
    @AppStorage("briefing.stanceTipDismissed") private var isStanceTipDismissed = false

    /// The stance feature lives a scroll down inside a bill, so until the user
    /// has taken one (or waved the tip away) the feed points to it.
    private var showsStanceTip: Bool {
        !isStanceTipDismissed && (stancesStore?.records.isEmpty ?? false)
    }

    /// Whether there's anything to show; the feed omits the row otherwise.
    /// (The tip alone doesn't count — it rides along with real content so a
    /// feed with no delegation yet isn't led by a bare promo.)
    var hasContent: Bool { upcomingElection != nil || !votes.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsStanceTip {
                StanceTipCard { withAnimation(.snappy) { isStanceTipDismissed = true } }
                    .padding(.horizontal)
                    .transition(.opacity)
            }

            if let upcomingElection {
                ElectionCountdownCard(
                    election: upcomingElection.election,
                    days: upcomingElection.days,
                    houseMember: representatives.first { $0.office == .representative }
                )
                .padding(.horizontal)
            }

            if !votes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("How Your Reps Voted")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .padding(.horizontal)
                        .accessibilityAddTraits(.isHeader)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(votes) { item in
                                BriefingVoteCard(item: item)
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }
}

// MARK: - Stance tip

private struct StanceTipCard: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hand.thumbsup.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.gradient, in: .circle)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("Do your reps vote your way?")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Open any bill and mark it Support or Oppose. Politica scores each of your representatives against where you stand.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(6)
                    .background(.quaternary, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(12)
        .background(.tint.opacity(0.1), in: .rect(cornerRadius: 16))
    }
}

// MARK: - Election countdown

private struct ElectionCountdownCard: View {
    let election: Election
    let days: Int
    /// The user's House member, whose seat is on every federal ballot.
    let houseMember: Representative?

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(days, format: .number)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(days == 1 ? "day" : "days")
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
            }
            .foregroundStyle(.white)
            .frame(width: 64, height: 64)
            .background(Color.accentColor.gradient, in: .rect(cornerRadius: 14))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(election.localizedOffice)
                    .font(.subheadline.weight(.semibold))
                Text(election.displayDate, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let houseMember, !houseMember.isNonVotingDelegate {
                    Text("\(houseMember.name)'s seat is on your ballot.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days == 0
            ? Text("\(election.localizedOffice) is today")
            : Text("\(days) days until the \(election.localizedOffice)"))
    }
}

// MARK: - Vote card

private struct BriefingVoteCard: View {
    let item: BriefingVote

    private var color: Color {
        switch item.vote.position {
        case .yea: .green
        case .nay: .red
        case .present: .orange
        case .notVoting: .secondary
        }
    }

    /// The measure's name without its trailing " — H.R. 123" code, which the
    /// narrow card has no room for.
    private var billName: String {
        item.vote.billTitle.components(separatedBy: " — ").first ?? item.vote.billTitle
    }

    var body: some View {
        if let reference = item.vote.legislationRef {
            NavigationLink(value: reference) { card }
                .buttonStyle(.plain)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                RepresentativePortrait(representative: item.representative, size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(MemberVote.lastName(fromDisplayName: item.representative.name))
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    Text(item.vote.date, format: .dateTime.month().day())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Text(item.vote.position.localizedName)
                    .font(.caption2.bold())
                    .foregroundStyle(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(color.opacity(0.15), in: .capsule)
            }

            Text(billName)
                .font(.footnote)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
        }
        .padding(12)
        .frame(width: 210)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        HomeBriefingView(representatives: SampleData.representatives)
    }
}
#endif
