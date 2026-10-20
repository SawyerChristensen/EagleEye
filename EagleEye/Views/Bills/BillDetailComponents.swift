//
//  BillDetailComponents.swift
//  EagleEye
//
//  Reusable presentation pieces for `BillDetailView` — the navigation-bar
//  title, the progress "filmstrip", the roll-call tally views, and the shared
//  party/vote color helpers. Kept in their own file so the screen itself stays
//  focused on layout and vote loading. Split out of BillDetailView.swift with
//  no behavior change.
//

import CoreLocation
import SwiftUI

// MARK: - Navigation title

/// The inline navigation-bar title for a bill: the word "Bill" with the
/// measure's code (e.g. "H.R. 1842") alongside it, so the exact code is only
/// revealed once the user opens the detail screen.
struct BillTitleLabel: View {
    let code: String?

    var body: some View {
        HStack(spacing: 6) {
            Text("Bill")
                .font(.headline)
            if let code {
                Text(code)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Progress strip

extension HorizontalAlignment {
    /// Centers the progress strip on the *current* stage badge rather than the
    /// strip's geometric middle, so the badge stays screen-centered while the
    /// past and next stages fan out to either side.
    enum ProgressCurrent: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[HorizontalAlignment.center] }
    }
    static let progressCurrent = HorizontalAlignment(ProgressCurrent.self)
}

/// A horizontal filmstrip of the bill's journey: the stage it just cleared
/// (dimmed, to the left), the stage it sits at now (the colored StatusBadge),
/// and the stage it advances to next (greyed, since it hasn't happened yet).
/// The flanking stages fade out where they exceed the view's bounds, keeping
/// the current stage centered and prominent — the same edge fade the home
/// feed's topic strip uses.
struct BillProgressStrip: View {
    let status: BillStatus
    let chamber: Chamber
    /// The chamber that defeated the bill, when it failed. A failed bill is a
    /// dead end: the strip shows the stage it cleared, then the red "Failed"
    /// badge, with no future stage since it advances no further.
    var failedChamber: Chamber? = nil

    var body: some View {
        // A hidden pill-height reference fills the available (already-padded)
        // width and fixes the row height, while the real pills sit in an overlay
        // so their combined width can exceed the row without ever forcing the
        // detail view wider than the screen (which would strip its padding).
        // Anything past the edges is clipped and faded — the same technique the
        // home feed's topic strip uses.
        Text(" ")
            .font(.caption.weight(.semibold))
            .padding(.vertical, 4)
            .hidden()
            .frame(maxWidth: .infinity)
            .overlay(alignment: Alignment(horizontal: .progressCurrent, vertical: .center)) {
                // A real HStack guarantees an 8pt gap between stages (so they can
                // never overlap), while the custom `.progressCurrent` alignment
                // pins the *current* badge's center — not the strip's geometric
                // middle — to the row's center, so the badge stays screen-centered
                // however wide the flanking labels are. `.fixedSize()` keeps the
                // pills at full width, letting them overflow and fade at the edges.
                HStack(spacing: 8) {
                    if failedChamber != nil {
                        // Dead end: the stage it cleared, then the failure. No
                        // next stage — the bill advances no further.
                        StepPill(label: status.displayLabel(chamber: chamber), symbolName: status.symbolName(chamber: chamber), kind: .past)
                        StatusBadge(status: status, chamber: chamber, failedChamber: failedChamber)
                            .alignmentGuide(.progressCurrent) { $0[HorizontalAlignment.center] }
                    } else {
                        if let previous = status.previousStage(chamber: chamber) {
                            StepPill(label: previous.displayLabel(chamber: chamber), symbolName: previous.symbolName(chamber: chamber), kind: .past)
                        }
                        StatusBadge(status: status, chamber: chamber)
                            .alignmentGuide(.progressCurrent) { $0[HorizontalAlignment.center] }
                        if let next = status.nextStage(chamber: chamber) {
                            StepPill(label: next.displayLabel(chamber: chamber), symbolName: next.symbolName(chamber: chamber), kind: .future)
                        }
                    }
                }
                .fixedSize()
            }
            .mask(edgeFade)
    }

    private var edgeFade: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: 28)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 28)
        }
    }
}

/// A flanking stage in the progress strip. A past stage reads in muted
/// secondary ink to show it's behind the bill; a future stage is greyed and
/// lighter still to signal it hasn't happened yet.
struct StepPill: View {
    enum Kind { case past, future }
    let label: String
    let symbolName: String
    let kind: Kind

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbolName)
                .accessibilityHidden(true)
            Text(label)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .foregroundStyle(kind == .past ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tertiary))
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            kind == .past ? Color(.systemGray5) : Color(.systemGray6),
            in: .capsule
        )
    }
}

extension BillStatus {
    /// The ordered stages a bill passes through, from introduction to
    /// enactment, arranged for the chamber it originated in — a Senate bill
    /// clears the Senate before the House, and a House bill the reverse.
    static func pipeline(originatingIn chamber: Chamber) -> [BillStatus] {
        switch chamber {
        case .house:
            [.introduced, .inCommittee, .passedHouse, .passedSenate, .toPresident, .enacted]
        case .senate:
            [.introduced, .inCommittee, .passedSenate, .passedHouse, .toPresident, .enacted]
        }
    }

    /// The stage immediately behind this one on the bill's path, or `nil` when
    /// this is the first stage.
    func previousStage(chamber: Chamber) -> BillStatus? {
        let stages = Self.pipeline(originatingIn: chamber)
        guard let index = stages.firstIndex(of: self), index > 0 else { return nil }
        return stages[index - 1]
    }

    /// The stage the bill advances to next, or `nil` once it has been enacted.
    func nextStage(chamber: Chamber) -> BillStatus? {
        let stages = Self.pipeline(originatingIn: chamber)
        guard let index = stages.firstIndex(of: self), index + 1 < stages.count else { return nil }
        return stages[index + 1]
    }
}

// MARK: - Tally

/// The full roll-call breakdown for one chamber: a summary bar, legend, and the
/// complete member-by-member list behind a disclosure. The user's own members
/// are surfaced once, combined across chambers, above every chamber's tally —
/// see `combinedUserVotes` in `BillDetailView`.
struct VoteTallyView: View {
    let tally: BillVoteTally
    let userRepIDs: Set<String>

    @State private var showAll = false

    /// Everyone, grouped by how they voted (Yea, Nay, Present, Not Voting) and
    /// alphabetical within each group.
    private var sortedAll: [MemberVote] {
        tally.memberVotes.sorted {
            let lhs = positionOrder($0.position), rhs = positionOrder($1.position)
            return lhs == rhs ? $0.name < $1.name : lhs < rhs
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            TallyBar(tally: tally)
            legend

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showAll.toggle() }
            } label: {
                Label(
                    showAll ? "Hide full roll call" : "Show all \(tally.total) votes",
                    systemImage: showAll ? "chevron.up" : "chevron.down"
                )
                .font(.subheadline)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)

            if showAll {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(sortedAll) { vote in
                        MemberVoteRow(vote: vote, highlighted: userRepIDs.contains(vote.id))
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let question = tally.question, !question.isEmpty {
                Text(question)
                    .font(.subheadline.weight(.semibold))
            }
            HStack(spacing: 8) {
                if let result = tally.result, !result.isEmpty {
                    resultBadge(result)
                }
                if let date = tally.date {
                    Text(date, format: .dateTime.month().day().year())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(String(localized: "Yea", comment: "Legend label for members who voted yes."), tally.yea, .green)
            legendItem(String(localized: "Nay", comment: "Legend label for members who voted no."), tally.nay, .red)
            if tally.present > 0 {
                legendItem(String(localized: "Present", comment: "Legend label for members who voted present without taking a position."), tally.present, .orange)
            }
            if tally.notVoting > 0 {
                legendItem(String(localized: "N/V", comment: "Legend label abbreviation for members who did not vote."), tally.notVoting, .gray)
            }
        }
        .font(.caption)
    }

    private func legendItem(_ label: String, _ count: Int, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text("\(count) \(label)").foregroundStyle(.secondary)
        }
    }

    private func resultBadge(_ result: String) -> some View {
        let passed = result.localizedCaseInsensitiveContains("pass")
            || result.localizedCaseInsensitiveContains("agreed")
        let color: Color = passed ? .green : .red
        return Text(result)
            .font(.caption.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: .capsule)
    }
}

/// A horizontal stacked bar showing the proportion of Yea / Nay / Present /
/// Not-Voting positions.
struct TallyBar: View {
    let tally: BillVoteTally

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                segment(.green, tally.yea, in: geo.size.width)
                segment(.red, tally.nay, in: geo.size.width)
                segment(.orange, tally.present, in: geo.size.width)
                segment(.gray, tally.notVoting, in: geo.size.width)
            }
        }
        .frame(height: 10)
        .clipShape(Capsule())
        // Purely decorative — the legend just below states the same Yea/Nay/
        // Present/Not-Voting counts as text, which is what VoiceOver should read.
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func segment(_ color: Color, _ count: Int, in totalWidth: CGFloat) -> some View {
        if count > 0 {
            color.frame(width: totalWidth * CGFloat(count) / CGFloat(max(tally.total, 1)))
        }
    }
}

/// A single member's row in the roll call: a party dot, name, state, and their
/// vote. Highlighted when the member is one of the user's own representatives.
struct MemberVoteRow: View {
    let vote: MemberVote
    var highlighted = false

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(partyColor(vote.party))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

            Text(vote.name)
                .font(.subheadline)
                .lineLimit(1)
            Text("(\(vote.party.abbreviation)-\(vote.state))")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: 8)

            Text(positionShort(vote.position))
                .font(.caption.bold())
                .foregroundStyle(positionColor(vote.position))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(positionColor(vote.position).opacity(0.15), in: .capsule)
        }
        .padding(.vertical, 2)
        .padding(.horizontal, highlighted ? 8 : 0)
        .background {
            if highlighted {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.yellow.opacity(0.12))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Shared helpers

func partyColor(_ party: Party) -> Color {
    switch party {
    case .democrat: .blue
    case .republican: .red
    case .independent: .purple
    }
}

func positionColor(_ position: VotePosition) -> Color {
    switch position {
    case .yea: .green
    case .nay: .red
    case .present: .orange
    case .notVoting: .gray
    }
}

func positionShort(_ position: VotePosition) -> String {
    switch position {
    case .yea: String(localized: "Yea", comment: "Short badge label for a “yea” vote.")
    case .nay: String(localized: "Nay", comment: "Short badge label for a “nay” vote.")
    case .present: String(localized: "Present", comment: "Short badge label for a member who voted present without taking a position.")
    case .notVoting: String(localized: "N/V", comment: "Short badge label abbreviation for a member who did not vote.")
    }
}

func positionOrder(_ position: VotePosition) -> Int {
    switch position {
    case .yea: 0
    case .nay: 1
    case .present: 2
    case .notVoting: 3
    }
}

// MARK: - Share

/// The share-sheet toolbar button shown on every bill detail screen (U.S.,
/// state, and the UK/Canada/Ireland feeds). Shares the bill's title and a
/// one-line status, plus a link when one is available — the `eagleeye://` deep
/// link for U.S. bills (opens the app straight to the bill), or the provider's
/// public bill page for the state / international feeds. Falls back to a
/// text-only share when there is no link (e.g. a state bill LegiScan gives no
/// page URL for).
struct BillShareLink: View {
    let title: String
    let status: String
    let url: URL?

    var body: some View {
        if let url {
            ShareLink(item: url, subject: Text(title), message: Text(status))
        } else {
            ShareLink(item: "\(title)\n\(status)")
        }
    }
}

// MARK: - Collapsible summary

/// Shows a long bill summary clipped to a few paragraphs behind a fade, with a
/// labeled button to read the rest. Short summaries pass straight through.
struct CollapsibleSummary<Content: View>: View {
    let isLong: Bool
    @ViewBuilder let content: () -> Content

    @State private var isExpanded = false
    /// Tall enough for roughly two paragraphs at the default text size; scales
    /// with Dynamic Type so larger text doesn't collapse to a sliver.
    @ScaledMetric(relativeTo: .body) private var collapsedHeight: CGFloat = 280

    var body: some View {
        if !isLong {
            content()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if isExpanded {
                    content()
                } else {
                    content()
                        // Lay the text out at its full height first; without
                        // this the height cap squeezes every paragraph down to
                        // a truncated line or two instead of clipping the tail.
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxHeight: collapsedHeight, alignment: .top)
                        .clipped()
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .black, location: 0),
                                    .init(color: .black, location: 0.7),
                                    .init(color: .clear, location: 1),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        // The clipped text is still fully readable to VoiceOver;
                        // the button below just expands it visually.
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { isExpanded.toggle() }
                } label: {
                    Label(
                        isExpanded ? "Show Less" : "Read Full Summary",
                        systemImage: isExpanded ? "chevron.up" : "chevron.down"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
            }
        }
    }
}

// MARK: - Environment

private struct UserRepBioguideIDsKey: EnvironmentKey {
    static let defaultValue: Set<String> = []
}

private struct UserRepMatchKeysKey: EnvironmentKey {
    static let defaultValue: Set<String> = []
}

private struct HouseFloorBillKeysKey: EnvironmentKey {
    static let defaultValue: Set<String> = []
}

private struct UserRepresentativesKey: EnvironmentKey {
    static let defaultValue: [Representative] = []
}

private struct UserCoordinateKey: EnvironmentKey {
    static let defaultValue: CLLocationCoordinate2D? = nil
}

extension EnvironmentValues {
    /// Normalized keys ("119-HR-5334") of the bills on this week's House floor
    /// schedule while votes are still ahead; empty once the House has left.
    var houseFloorBillKeys: Set<String> {
        get { self[HouseFloorBillKeysKey.self] }
        set { self[HouseFloorBillKeysKey.self] = newValue }
    }

    /// The user's own members of Congress, so a bill's detail screen can offer
    /// to contact them about it. Empty until the delegation has loaded.
    var userRepresentatives: [Representative] {
        get { self[UserRepresentativesKey.self] }
        set { self[UserRepresentativesKey.self] = newValue }
    }

    /// Bioguide IDs of the user's own representatives, used to surface their
    /// votes at the top of a bill's House roll-call breakdown.
    var userRepBioguideIDs: Set<String> {
        get { self[UserRepBioguideIDsKey.self] }
        set { self[UserRepBioguideIDsKey.self] = newValue }
    }

    /// The coordinate the delegation was last resolved for, used by the home
    /// briefing to sort nearby early-voting sites and drop boxes by distance
    /// on-device. `nil` until a location or ZIP has been resolved.
    var userCoordinate: CLLocationCoordinate2D? {
        get { self[UserCoordinateKey.self] }
        set { self[UserCoordinateKey.self] = newValue }
    }

    /// State+surname keys (see `MemberVote.matchKey`) for the user's own
    /// members, used to surface their votes in a Senate tally, whose roster
    /// carries no Bioguide ID to match on.
    var userRepMatchKeys: Set<String> {
        get { self[UserRepMatchKeysKey.self] }
        set { self[UserRepMatchKeysKey.self] = newValue }
    }
}
