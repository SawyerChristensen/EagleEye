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

import CoreLocation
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
    /// This week's House floor schedule, when one is published.
    var floorSchedule: HouseFloorSchedule? = nil
    var onOpenFloorSchedule: (HouseFloorSchedule) -> Void = { _ in }
    /// The auto-refreshed calendar overlay; defaults to the on-device cache.
    var liveCalendar: CongressCalendarLive? = CongressCalendarLiveStore.cached()
    /// Nearby early-voting sites and drop boxes, when a lookup has succeeded.
    /// Fetched by the feed only while an election is actually running, so this
    /// is `nil` for most of the cycle.
    var votingFeed: VotingLocationFeed? = nil
    /// Where to measure those sites from; `nil` until a location or ZIP has
    /// resolved, in which case the card stays away rather than guessing.
    var userCoordinate: CLLocationCoordinate2D? = nil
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

    /// The voting-locations card, or `nil` when there's no feed, no origin to
    /// measure from, or nothing in the feed worth a row.
    private var votingCard: VotingLocationsCard? {
        guard let votingFeed, let userCoordinate else { return nil }
        let card = VotingLocationsCard(feed: votingFeed, origin: userCoordinate)
        return card.hasContent ? card : nil
    }

    /// Optional so previews without the store still render.
    @Environment(StancesStore.self) private var stancesStore: StancesStore?
    @AppStorage("briefing.stanceTipDismissed") private var isStanceTipDismissed = false

    /// The stance feature lives a scroll down inside a bill, so until the user
    /// has taken one (or waved the tip away) the feed points to it.
    private var showsStanceTip: Bool {
        !isStanceTipDismissed && (stancesStore?.records.isEmpty ?? false)
    }

    /// Each chamber's recess status today, from the calendars, with the House's
    /// corrected by a floor schedule published for this week.
    private var recessStatuses: [(chamber: Chamber, status: CongressCalendarDirectory.Status)] {
        [
            (.house, CongressCalendarDirectory.houseStatus(on: now, live: liveCalendar, floorSchedule: floorSchedule)),
            (.senate, CongressCalendarDirectory.status(of: .senate, on: now, live: liveCalendar)),
        ]
    }

    private var isHouseAway: Bool {
        if case .recess = recessStatuses[0].status { true } else { false }
    }

    /// True when at least one chamber is away — the only time the card earns
    /// its space. With both meeting (or the calendar out of date) it's absent.
    private var showsRecessCard: Bool {
        recessStatuses.contains { if case .recess = $0.status { true } else { false } }
    }

    /// Whether there's anything to show; the feed omits the row otherwise.
    /// (The tip alone doesn't count — it rides along with real content so a
    /// feed with no delegation yet isn't led by a bare promo.)
    var hasContent: Bool {
        upcomingElection != nil || !votes.isEmpty || showsRecessCard || floorSchedule != nil || votingCard != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsStanceTip {
                StanceTipCard { withAnimation(.snappy) { isStanceTipDismissed = true } }
                    .padding(.horizontal)
                    .transition(.opacity)
            }

            // The election countdown and recess notice share one card: as
            // separate cards they pushed the first bill most of the way down
            // the screen, and the feed is what people came for.
            if upcomingElection != nil || showsRecessCard || floorSchedule != nil || votingCard != nil {
                VStack(alignment: .leading, spacing: 10) {
                    if let floorSchedule {
                        HouseFloorBriefingRow(
                            schedule: floorSchedule,
                            isHouseAway: isHouseAway,
                            onOpen: { onOpenFloorSchedule(floorSchedule) }
                        )
                        if upcomingElection != nil || showsRecessCard || votingCard != nil { Divider() }
                    }
                    if let upcomingElection {
                        ElectionCountdownCard(
                            election: upcomingElection.election,
                            days: upcomingElection.days,
                            houseMember: representatives.first { $0.office == .representative }
                        )
                    }
                    // Voting locations sit directly under the countdown: the
                    // countdown is what makes them urgent, and together they
                    // answer "when" and "where" in one glance.
                    if let votingCard {
                        if upcomingElection != nil { Divider() }
                        votingCard
                    }
                    if upcomingElection != nil || votingCard != nil, showsRecessCard {
                        Divider()
                    }
                    if showsRecessCard {
                        CongressRecessCard(statuses: recessStatuses)
                    }
                }
                .padding(12)
                .cardBackground()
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

    /// Scales with Dynamic Type so the glyph never outgrows its circle.
    @ScaledMetric(relativeTo: .title3) private var iconDiameter: CGFloat = 40

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hand.thumbsup.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: iconDiameter, height: iconDiameter)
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

// MARK: - Recess

/// Says which chamber is away and when it's back, so a quiet feed reads as
/// "Congress is out" rather than "the app is stale".
private struct CongressRecessCard: View {
    let statuses: [(chamber: Chamber, status: CongressCalendarDirectory.Status)]

    /// Matches `ElectionCountdownCard.tileSide` so the two rows' text aligns.
    @ScaledMetric(relativeTo: .title) private var columnWidth: CGFloat = 48
    @ScaledMetric(relativeTo: .title3) private var iconDiameter: CGFloat = 36

    private var chambersInRecess: [Chamber] {
        statuses.compactMap { if case .recess = $0.status { $0.chamber } else { nil } }
    }

    private var title: String {
        switch chambersInRecess {
        case [.house, .senate], [.senate, .house]:
            String(localized: "Congress is in recess", comment: "Home feed card title when both chambers are away.")
        case [.house]:
            String(localized: "The House is in recess", comment: "Home feed card title when only the House is away.")
        default:
            String(localized: "The Senate is in recess", comment: "Home feed card title when only the Senate is away.")
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "moon.zzz.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: iconDiameter, height: iconDiameter)
                .background(Color.indigo.gradient, in: .circle)
                .frame(width: columnWidth)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                // Only the chambers that are away get a line; the title already
                // implies the other one isn't ("The House is in recess").
                ForEach(statuses.filter { chambersInRecess.contains($0.chamber) }, id: \.chamber) { item in
                    Text(detail(for: item.chamber, status: item.status))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(for chamber: Chamber, status: CongressCalendarDirectory.Status) -> String {
        let name = chamber.localizedName
        switch status {
        case .recess(_, let returns?):
            let day = returns.date.formatted(.dateTime.weekday(.wide).month(.wide).day())
            return String(localized: "\(name): back in session \(day).", comment: "Recess card line. First placeholder is House or Senate, second a date like “Thursday, October 1”.")
        case .recess(let through, nil):
            let day = through.date.formatted(.dateTime.month(.wide).day())
            return String(localized: "\(name): out through \(day); no return date announced yet.", comment: "Recess card line when the chamber's return isn't on the published calendar. First placeholder is House or Senate, second a date.")
        case .legislativePeriod:
            // Deliberately not "in session today": neither chamber sits every
            // day of a legislative period, and the calendars don't say which.
            return String(localized: "\(name): not in recess.", comment: "Recess card line for the chamber that is not in recess. Placeholder is House or Senate.")
        case .unknown:
            return String(localized: "\(name): schedule not available.", comment: "Recess card line when the app has no verified calendar for that chamber and date. Placeholder is House or Senate.")
        }
    }
}

// MARK: - Election countdown

private struct ElectionCountdownCard: View {
    let election: Election
    let days: Int
    /// The user's House member, whose seat is on every federal ballot.
    let houseMember: Representative?

    @ScaledMetric(relativeTo: .title) private var tileSide: CGFloat = 48
    @ScaledMetric(relativeTo: .title) private var numberSize: CGFloat = 22

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(days, format: .number)
                    .font(.system(size: numberSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(days == 1 ? "day" : "days")
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(.white)
            .padding(4)
            .frame(width: tileSide, height: tileSide)
            .background(Color.accentColor.gradient, in: .rect(cornerRadius: 12))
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days == 0
            ? Text("\(election.localizedOffice) is today")
            : Text("\(days) days until the \(election.localizedOffice)"))
    }
}

// MARK: - Vote card

private struct BriefingVoteCard: View {
    let item: BriefingVote

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var cardWidth: CGFloat = 210
    @ScaledMetric(relativeTo: .footnote) private var portraitSize: CGFloat = 30
    @ScaledMetric(relativeTo: .footnote) private var titleMinHeight: CGFloat = 50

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

    private var positionPill: some View {
        Text(item.vote.position.localizedName)
            .font(.caption2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15), in: .capsule)
            .fixedSize()
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                RepresentativePortrait(representative: item.representative, size: portraitSize)
                VStack(alignment: .leading, spacing: 0) {
                    Text(MemberVote.lastName(fromDisplayName: item.representative.name))
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    Text(item.vote.date, format: .dateTime.month().day())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                // At accessibility sizes the pill moves to its own line below,
                // where it has room; squeezed in here it crushed the name.
                if !dynamicTypeSize.isAccessibilitySize { positionPill }
            }
            if dynamicTypeSize.isAccessibilitySize { positionPill }

            Text(billName)
                .font(.footnote)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: titleMinHeight, alignment: .topLeading)
        }
        .padding(12)
        // Capped so one card never outgrows the screen at the largest sizes.
        .frame(width: min(cardWidth, 330))
        .cardBackground()
        .contentShape(AppCard.shape)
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
