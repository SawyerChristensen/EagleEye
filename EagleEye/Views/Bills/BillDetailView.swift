//
//  BillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in the home feed. Below the bill's
//  summary it discloses the full roll-call tally — who voted and which way —
//  with the user's own representatives surfaced on top.
//
//  The roll-call section lives in `BillDetailView+Votes.swift`; the reusable
//  row/strip/tally views and shared helpers live in `BillDetailComponents.swift`.
//

import SwiftUI

struct BillDetailView: View {
    let bill: Bill

    /// The user's representatives, so their votes float to the top of the tally.
    /// House rows are matched by Bioguide ID; the Senate roster has none, so
    /// senators are matched by a state+surname key instead.
    @Environment(\.userRepBioguideIDs) var userRepIDs
    @Environment(\.userRepMatchKeys) var userRepMatchKeys
    @Environment(BookmarksStore.self) private var bookmarksStore
    /// Optional: bill detail is also shown from stacks that don't inject it.
    @Environment(FollowedTopicsStore.self) private var followedTopicsStore: FollowedTopicsStore?
    /// Optional for the same reason; only consulted by `PremiumFeature` checks.
    @Environment(PoliticaPlusStore.self) private var politicaPlusStore: PoliticaPlusStore?
    @Environment(\.houseFloorBillKeys) private var houseFloorBillKeys

    private var isOnHouseFloorThisWeek: Bool {
        guard !bill.houseHasActed,
              let key = AlignmentCalculator.normalizedKey(congress: bill.congress, type: bill.billType, number: bill.billNumber)
        else { return false }
        return houseFloorBillKeys.contains(key)
    }

    /// The user's delegation, for the "Contact Your Reps" sheet.
    @Environment(\.userRepresentatives) private var userRepresentatives
    @State private var isContactSheetPresented = false

    private let service = CongressService()
    @State var voteLoad: VoteLoadState = .loading
    /// A chamber whose roll call on this bill couldn't be read (Senate.gov
    /// turns some networks away), so the section says so instead of implying
    /// it passed without a recorded vote. Internal for `+Votes`.
    @State var unreadableChamber: Chamber?
    /// The bill's action history; nil until loaded (the section is simply
    /// absent meanwhile, and stays absent if the lookup fails).
    @State private var timeline: BillTimeline?
    /// Sponsor, cosponsors and official links; nil until loaded.
    @State private var sponsorship: BillSponsorship?

    enum VoteLoadState {
        case loading
        case recorded([BillVoteTally])
        case unrecorded(PassageMethod?)
    }

    /// The date of the bill's most recent action. The feed's `latestActionDate`
    /// can lag behind a roll-call vote that Congress.gov records separately, so
    /// once a recorded vote is loaded we surface whichever date is newer rather
    /// than showing a "last action" that predates the vote just above it.
    private var lastActionDate: Date {
        var newest = bill.latestActionDate
        if case .recorded(let tallies) = voteLoad,
           let newestVote = tallies.compactMap(\.date).max() {
            newest = max(newest, newestVote)
        }
        // The action history is the authoritative record; once it's loaded the
        // footer must never name an earlier day than the History section's top row.
        if let newestAction = timeline?.allActions.first?.date {
            newest = max(newest, newestAction)
        }
        return newest
    }

    /// The user's representatives' votes on this bill once a roll call has
    /// loaded, for the stance card's "voted your way" line.
    private var loadedUserVotes: [MemberVote] {
        if case .recorded(let tallies) = voteLoad {
            // Passage questions only: on a motion to table, a Yea isn't support.
            return combinedUserVotes(in: tallies.filter { CongressService.isSignificant(question: $0.question) })
        }
        return []
    }

    /// Summaries longer than this open collapsed, so the stance card, contact
    /// button, and roll call below aren't buried under several screens of text.
    private static let longSummaryThreshold = 900

    /// The summary split into its paragraphs, so each renders as its own block
    /// rather than one undifferentiated wall of text.
    private var summaryParagraphs: [String] {
        bill.summary
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        Text(bill.displayName)
                            .font(.title.bold())
                            //.fontDesign(.serif)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)

                        if let expansion = bill.acronymExpansion {
                            Text(expansion)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }

                    BillProgressStrip(status: bill.status, chamber: bill.chamber, failedChamber: bill.failedChamber)

                    if isOnHouseFloorThisWeek {
                        Label("Scheduled for a House vote this week", systemImage: "list.bullet.clipboard.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.orange.opacity(0.14), in: .capsule)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)

                Divider()

                // A gut-and-amend swapped in this bill's current text; show what
                // it used to be, since the summary below now describes something
                // the user may not recognize as the "same" bill they last saw.
                if let previousTitle = bill.previousTitle {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Previously the \(previousTitle)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if let previousSummary = bill.previousSummary, !previousSummary.isEmpty {
                            Text(previousSummary)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if !bill.topics.isEmpty {
                    WrappingHStack(spacing: 6, lineSpacing: 6) {
                        ForEach(bill.topics, id: \.self) { topic in
                            Label(PolicyArea.localizedName(for: topic), systemImage: PolicyArea.symbolName(for: topic))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.secondary.opacity(0.1), in: .capsule)

                            if let followedTopicsStore, PremiumFeature.followedTopics.isAvailable(with: politicaPlusStore) {
                                let isFollowing = followedTopicsStore.isFollowing(topic)
                                Button {
                                    followedTopicsStore.toggle(topic)
                                    if isFollowing { Haptics.selection() } else { Haptics.success() }
                                } label: {
                                    Label(
                                        isFollowing
                                            ? String(localized: "Following", comment: "Feed filter chip: only bills in topics the user follows.")
                                            : String(localized: "Follow", comment: "Button that starts following a bill's policy area."),
                                        systemImage: isFollowing ? "star.fill" : "star"
                                    )
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .foregroundStyle(isFollowing ? Color.yellow : Color.accentColor)
                                    .background(
                                        (isFollowing ? Color.yellow : Color.accentColor).opacity(0.14),
                                        in: .capsule
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Hidden entirely where the on-device model isn't available, so
                // a locked card never advertises something the device can't do.
                if BillExplainer.isAvailable, BillExplainer.canExplain(bill) {
                    PremiumGate(feature: .plainEnglishExplainer) {
                        BillExplainerCard(bill: bill)
                    }
                }

                Text("Summary")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                CollapsibleSummary(isLong: bill.summary.count > Self.longSummaryThreshold) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(summaryParagraphs.enumerated()), id: \.offset) { _, paragraph in
                            Text(paragraph)
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                // Only live bills can be keyed for a stance; sample data has no
                // identifiers to match a representative's votes against.
                if bill.stableKey != nil {
                    BillStanceCard(bill: bill, userVotes: loadedUserVotes)
                        .padding(.top, 4)

                    if !userRepresentatives.isEmpty {
                        Button {
                            isContactSheetPresented = true
                        } label: {
                            Label("Contact Your Reps About This Bill", systemImage: "phone.bubble")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Divider()
                    .padding(.top, 4)

                votesSection

                if let sponsorship, !sponsorship.sponsors.isEmpty {
                    Divider()
                        .padding(.top, 8)

                    BillSponsorsSection(sponsorship: sponsorship)
                }

                if let timeline, !timeline.isEmpty {
                    Divider()
                        .padding(.top, 8)

                    BillTimelineSection(timeline: timeline)
                }

                Divider()
                    .padding(.top, 8)

                Text("Last action on \(lastActionDate, format: .dateTime.month().day().year())")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .readableContentWidth()
            .padding(.bottom)
            //.padding(.top, 4)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                BillTitleLabel(code: bill.displayCode)
            }
            ToolbarItem(placement: .topBarTrailing) {
                BillShareLink(
                    title: bill.displayName,
                    status: bill.shareStatusLine,
                    url: bill.deepLinkURL
                )
            }
            if bill.stableKey != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    let isBookmarked = bookmarksStore.isBookmarked(bill)
                    Button {
                        bookmarksStore.toggleBookmark(for: bill)
                        if isBookmarked { Haptics.selection() } else { Haptics.success() }
                    } label: {
                        Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    }
                    .accessibilityLabel(isBookmarked
                        ? String(localized: "Remove Bookmark", comment: "Accessibility label for the button that un-bookmarks a bill.")
                        : String(localized: "Bookmark", comment: "Accessibility label for the button that bookmarks a bill so the user is notified when its status changes.")
                    )
                }
            }
        }
        .task { await loadVotesAndTimeline() }
        .task { await loadSponsorship() }
        .sheet(isPresented: $isContactSheetPresented) {
            ContactRepsSheet(bill: bill, representatives: userRepresentatives)
        }
    }

    // MARK: - Vote loading

    /// Loads the roll calls and the History timeline together. Both come from
    /// the bill's action feed, so it's fetched once and shared rather than
    /// requested twice.
    private func loadVotesAndTimeline() async {
        guard let congress = bill.congress,
              let type = bill.billType,
              let number = bill.billNumber else {
            voteLoad = .unrecorded(nil)
            return
        }

        // Show the last-known state instantly (e.g. offline, or a bill
        // reopened from a profile) while a fresh lookup runs in the background.
        if let cached = BillDetailCache.cachedVoteOutcome(congress: congress, type: type, number: number) {
            apply(cached)
        } else {
            voteLoad = .loading
        }
        if let cached = BillDetailCache.cachedTimeline(congress: congress, type: type, number: number) {
            timeline = cached
        }

        guard let actions = await service.billActions(congress: congress, type: type, number: number) else {
            // The lookup failed (e.g. no connection) — keep showing whatever
            // was cached rather than clobbering it.
            if case .loading = voteLoad { voteLoad = .unrecorded(nil) }
            return
        }

        // The timeline needs nothing further, so it lands first; resolving the
        // roll calls to full rosters takes more requests.
        let fetchedTimeline = BillTimeline.make(from: actions.actions)
        timeline = fetchedTimeline
        BillDetailCache.cacheTimeline(fetchedTimeline, congress: congress, type: type, number: number)

        // An outcome missing a roll call it couldn't read keeps the cached
        // one if that already has it.
        let cached = BillDetailCache.cachedVoteOutcome(congress: congress, type: type, number: number)
        let outcome = await service.billVote(congress: congress, actions: actions).replacing(cached)
        apply(outcome)
        BillDetailCache.cacheVoteOutcome(outcome, congress: congress, type: type, number: number)
    }

    private func loadSponsorship() async {
        guard let congress = bill.congress,
              let type = bill.billType,
              let number = bill.billNumber else { return }
        if let cached = BillDetailCache.cachedSponsorship(congress: congress, type: type, number: number) {
            sponsorship = cached
        }
        if let fetched = await service.billSponsorship(congress: congress, type: type, number: number) {
            sponsorship = fetched
            BillDetailCache.cacheSponsorship(fetched, congress: congress, type: type, number: number)
        }
    }

    private func apply(_ outcome: BillVoteOutcome) {
        unreadableChamber = nil
        switch outcome {
        case .recorded(let tallies): voteLoad = .recorded(tallies)
        case .unrecorded(let method): voteLoad = .unrecorded(method)
        case .unavailable: voteLoad = .unrecorded(nil)
        case .incomplete(let tallies, let chamber):
            voteLoad = tallies.isEmpty ? .unrecorded(nil) : .recorded(tallies)
            unreadableChamber = chamber
        }
    }
}

// MARK: - Member bill detail loader

/// Loads a referenced bill's full detail on demand, then shows it with
/// `BillDetailView`. Used when a bill is tapped from a representative's profile,
/// where only the bill's identifiers (not its summary) are on hand.
struct MemberBillDetailView: View {
    let reference: LegislationRef

    private let service = CongressService()
    @State private var bill: Bill?
    @State private var isLoading = true

    var body: some View {
        Group {
            if let bill {
                BillDetailView(bill: bill)
            } else if isLoading {
                ProgressView("Loading bill…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "Bill Unavailable",
                    systemImage: "doc.questionmark",
                    description: Text("This bill's details couldn't be loaded.")
                )
            }
        }
        .navigationTitle("Bill")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Show the last-fetched detail instantly while a fresh one loads,
            // so the bill is still viewable offline once it's been opened before.
            if let cached = BillDetailCache.cachedBill(for: reference) {
                bill = cached
                isLoading = false
            }
            if let fetched = await service.billDetail(for: reference) {
                bill = fetched
                BillDetailCache.cacheBill(fetched, for: reference)
            }
            isLoading = false
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        BillDetailView(bill: SampleData.bills[0])
    }
    .environment(BookmarksStore())
    .environment(StancesStore())
}
#endif
