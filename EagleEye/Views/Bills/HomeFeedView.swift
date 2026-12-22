//
//  HomeFeedView.swift
//  EagleEye
//
//  The center "Home" tab: a feed of bills moving through Congress.
//

import CoreLocation
import SwiftUI

struct HomeFeedView: View {
    let bills: [Bill]
    var isLoading: Bool = false /// True while bills are being fetched and there's nothing to show yet.
    var statusMessage: String? = nil /// A note shown above the feed when the latest refresh couldn't replace the data.
    var isLoadingMore: Bool = false /// True while an additional page is being fetched below the current bills.
    var onRefresh: (() async -> Void)? = nil /// Pull-to-refresh handler; omitted in previews and when not applicable.
    var onLoadMore: (() async -> Void)? = nil /// Called when the user scrolls near the bottom, to fetch the next page.
    /// A bill to open immediately, e.g. tapped from the home screen widget.
    /// Consumed (set back to `nil`) once pushed, so tapping the widget again
    /// still navigates even if the feed is already showing that bill.
    @Binding var deepLinkedBill: LegislationRef?
    /// Gates every legislature other than the user's home-region one (see
    /// `HomeFeedLegislature.freeForCurrentRegion`) behind Politica+.
    var politicaPlusStore: PoliticaPlusStore

    /// The policy areas the user follows, for the "Following" filter.
    @Environment(FollowedTopicsStore.self) private var followedTopicsStore
    @State private var isTopicPickerPresented = false
    /// This week's House floor schedule; nil when none is published (recess).
    @State private var floorSchedule: HouseFloorSchedule?
    /// The recess calendar's live overlay, refreshed at most daily.
    @State private var liveCalendar: CongressCalendarLive?
    /// Nearby early-voting sites and drop boxes, looked up by `ContentView`
    /// only while an election is actually running (the map shares it).
    var votingFeed: VotingLocationFeed? = nil

    /// Bills on this week's House schedule with their vote still ahead, for
    /// the flag on the bill screen. Empty once the House has left for the week.
    private var upcomingFloorKeys: Set<String> {
        guard let floorSchedule else { return [] }
        if case .recess = CongressCalendarDirectory.houseStatus(live: liveCalendar, floorSchedule: floorSchedule) { return [] }
        return Set(floorSchedule.categories.flatMap(\.items).compactMap { item in
            item.reference.flatMap {
                AlignmentCalculator.normalizedKey(congress: $0.congress, type: $0.type, number: $0.number)
            }
        })
    }

    /// Stands in for "any topic I follow" in the chip row, alongside the real
    /// topic names. Not a valid policy-area name, so it can't collide with one.
    private static let followingFilter = "__following__"

    /// The user's delegation, for the briefing strip above the feed.
    @Environment(\.userRepresentatives) private var userRepresentatives
    @Environment(\.userCoordinate) private var userCoordinate

    @State private var path = NavigationPath()

    @State private var isSearchPresented = false
    @State private var isSavedBillsPresented = false
    @State private var isPaywallPresented = false
    /// The last-picked topic filter, persisted across launches. Empty means
    /// "All"; a value no longer present in the loaded feed is ignored (see
    /// `selectedTopic`) rather than showing an empty feed.
    @AppStorage("homeFeed.topicFilter") private var storedTopic = ""
    /// The last-picked legislature, persisted across launches. Defaults to the
    /// U.S. Congress feed this view renders natively; any other value swaps the
    /// feed for that country's `*BillsFeedView` (see `internationalFeed`).
    @AppStorage("homeFeed.legislature") private var storedLegislature = HomeFeedLegislature.unitedStates.rawValue

    init(
        bills: [Bill],
        isLoading: Bool = false,
        statusMessage: String? = nil,
        isLoadingMore: Bool = false,
        onRefresh: (() async -> Void)? = nil,
        onLoadMore: (() async -> Void)? = nil,
        deepLinkedBill: Binding<LegislationRef?> = .constant(nil),
        politicaPlusStore: PoliticaPlusStore,
        votingFeed: VotingLocationFeed? = nil
    ) {
        self.bills = bills
        self.isLoading = isLoading
        self.statusMessage = statusMessage
        self.isLoadingMore = isLoadingMore
        self.onRefresh = onRefresh
        self.onLoadMore = onLoadMore
        self._deepLinkedBill = deepLinkedBill
        self.politicaPlusStore = politicaPlusStore
        self.votingFeed = votingFeed
    }

    /// Topics actually present among the loaded `bills`, alphabetized, so the
    /// filter never offers a chip with zero matches. Mirrors
    /// `BillSearchView.availableTopics`.
    private var availableTopics: [String] {
        Set(bills.flatMap(\.topics)).sorted()
    }

    /// The active topic filter, or `nil` for "All". A persisted topic that
    /// isn't present in the current feed is treated as "All" rather than
    /// hiding every bill.
    private var selectedTopic: String? {
        if storedTopic == Self.followingFilter {
            return followedTopicsStore.topics.isEmpty ? nil : storedTopic
        }
        guard !storedTopic.isEmpty, availableTopics.contains(storedTopic) else { return nil }
        return storedTopic
    }

    /// The chips offered: "Following" first once the user follows anything,
    /// then every topic present in the loaded feed.
    private var filterItems: [String] {
        (followedTopicsStore.topics.isEmpty ? [] : [Self.followingFilter]) + availableTopics
    }

    private func filterLabel(_ item: String) -> String {
        item == Self.followingFilter
            ? String(localized: "Following", comment: "Feed filter chip: only bills in topics the user follows.")
            : PolicyArea.localizedName(for: item)
    }

    private var topicBinding: Binding<String?> {
        Binding(
            get: { selectedTopic },
            set: { storedTopic = $0 ?? "" }
        )
    }

    /// The bills actually rendered: the full feed, narrowed to `selectedTopic`
    /// when one is set. Pagination stays keyed to the unfiltered `bills`.
    private var displayedBills: [Bill] {
        guard let selectedTopic else { return bills }
        if selectedTopic == Self.followingFilter {
            return bills.filter(followedTopicsStore.follows)
        }
        return bills.filter { $0.topics.contains(selectedTopic) }
    }

    /// The active legislature, resolved from the persisted raw value.
    ///
    /// Parked for this release (owner, 2026-10-20): the feed is the U.S.
    /// Congress only while the app focuses on representatives, the governor
    /// and the map. The globe menu is commented out below; restore it and the
    /// commented line here to bring the other legislatures back. A persisted
    /// non-U.S. pick is deliberately ignored rather than stranding someone on
    /// a feed with no way to switch.
    private var legislature: HomeFeedLegislature {
        // HomeFeedLegislature(rawValue: storedLegislature) ?? .unitedStates
        .unitedStates
    }

    /// The legislature this device's region reads for free.
    private var freeLegislature: HomeFeedLegislature { .freeForCurrentRegion }

    /// Whether the selected legislature's feed may be shown: the free one
    /// always, any other only with Politica+.
    private var isLegislatureAvailable: Bool {
        legislature == freeLegislature || politicaPlusStore.isUnlocked
    }

    private var legislatureBinding: Binding<HomeFeedLegislature> {
        Binding(
            get: { legislature },
            set: { storedLegislature = $0.rawValue }
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if !isLegislatureAvailable {
                    lockedLegislatureFeed
                } else if legislature == .unitedStates {
                    unitedStatesFeed
                } else {
                    internationalFeed
                }
            }
            .toolbar {
                // Other legislatures are parked for this release — see
                // `legislature` above.
                // ToolbarItem(placement: .navigationBarLeading) {
                //     legislatureMenu
                // }
                if legislature == .unitedStates && isLegislatureAvailable {
                    // Search first, then Saved Bills at the far right, the
                    // same order as Your Reps' search and Settings.
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isSearchPresented = true
                        } label: {
                            TabRootIcon("magnifyingglass")
                        }
                        .accessibilityLabel("Search Bills")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isSavedBillsPresented = true
                        } label: {
                            TabRootIcon("bookmark")
                        }
                        .accessibilityLabel("Saved Bills")
                    }
                }
            }
            .navigationDestination(for: Bill.self) { bill in
                BillDetailView(bill: bill)
            }
            .navigationDestination(for: HouseFloorDestination.self) { destination in
                HouseFloorView(schedule: destination.schedule)
            }
            .task {
                // The cached copy first (cheap, in-memory after the first read),
                // then whatever a refresh brings.
                liveCalendar = CongressCalendarLiveStore.cached()
                async let floor = HouseFloorService().schedule()
                async let calendar = CongressCalendarLiveStore.refreshIfNeeded()
                floorSchedule = await floor
                liveCalendar = await calendar
            }
            .navigationDestination(for: LegislationRef.self) { reference in
                MemberBillDetailView(reference: reference)
            }
            // A bill's sponsors and cosponsors link to their profiles.
            .navigationDestination(for: RepresentativeRef.self) { reference in
                MemberProfileDeepLinkView(bioguideID: reference.bioguideID)
            }
        }
        .onChange(of: deepLinkedBill, initial: true) { _, newValue in
            guard let newValue else { return }
            // Widget / share deep links are always U.S. bills — make sure that
            // feed is showing before pushing onto its navigation stack.
            storedLegislature = HomeFeedLegislature.unitedStates.rawValue
            path.append(newValue)
            deepLinkedBill = nil
        }
        .sheet(isPresented: $isSearchPresented) {
            BillSearchView(bills: bills)
        }
        .sheet(isPresented: $isSavedBillsPresented) {
            SavedBillsView()
        }
        .sheet(isPresented: $isTopicPickerPresented) {
            if PremiumFeature.followedTopics.isAvailable(with: politicaPlusStore) {
                FollowedTopicsView()
            } else {
                PoliticaPlusPaywallView(store: politicaPlusStore) { isTopicPickerPresented = false }
            }
        }
        .sheet(isPresented: $isPaywallPresented) {
            PoliticaPlusPaywallView(store: politicaPlusStore)
        }
        // After the sheets, so Saved Bills and Search inherit it too; applied
        // inside them it reached only the feed's own stack.
        .environment(\.houseFloorBillKeys, upcomingFloorKeys)
    }

    /// Shown in place of the feed when a Politica+-gated legislature is
    /// selected without the unlock. Selecting the free legislature from the
    /// globe menu, or buying Politica+, swaps the real feed back in.
    private var lockedLegislatureFeed: some View {
        ContentUnavailableView {
            Label(legislature.menuTitle, systemImage: "lock.fill")
        } description: {
            Text("\(legislature.menuTitle) is part of Politica+. \(freeLegislature.flag) \(freeLegislature.menuTitle) stays free in your region.")
        } actions: {
            Button("Unlock with Politica+") { isPaywallPresented = true }
                .buttonStyle(.borderedProminent)
        }
        .tabRootTitle(Text(verbatim: legislature.menuTitle))
    }

    /// The top-left globe menu that switches the feed between national
    /// legislatures. Present on every legislature so it's always reachable.
    private var legislatureMenu: some View {
        Menu {
            Picker("Legislature", selection: legislatureBinding) {
                ForEach(HomeFeedLegislature.allCases) { option in
                    let locked = option != freeLegislature && !politicaPlusStore.isUnlocked
                    Text(verbatim: "\(option.flag)  \(option.menuTitle)\(locked ? "  🔒" : "")").tag(option)
                }
            }
        } label: {
            Image(systemName: "globe")
        }
        .accessibilityLabel("Choose Legislature")
    }

    /// The selected non-U.S. legislature's recent-bill feed — the same screen
    /// reached from the Other Legislatures hub. Each supplies its own
    /// navigation title and destinations.
    @ViewBuilder
    private var internationalFeed: some View {
        switch legislature {
        case .unitedStates: EmptyView()
        case .unitedKingdom: UKBillsFeedView()
        case .canada: CanadaBillsFeedView()
        case .ireland: IrelandBillsFeedView()
        case .australia: AustraliaBillsFeedView()
        case .germany: GermanyBillsFeedView()
        case .brazil: BrazilBillsFeedView()
        case .netherlands: NetherlandsBillsFeedView()
        case .sweden: SwedenBillsFeedView()
        case .norway: NorwayBillsFeedView()
        case .france: FranceBillsFeedView()
        }
    }

    /// The native U.S. Congress feed — the list, filter chips, and status
    /// banner this view has always rendered.
    private var unitedStatesFeed: some View {
        Group {
            if bills.isEmpty && isLoading {
                ProgressView("Loading bills…")
            } else if bills.isEmpty {
                errorCollectingBills
            } else {
                List {
                    // The personalized strip leads the unfiltered feed only —
                    // a topic filter is the user asking for just those bills.
                    if selectedTopic == nil {
                        let briefing = HomeBriefingView(
                            representatives: userRepresentatives,
                            floorSchedule: floorSchedule,
                            onOpenFloorSchedule: { path.append(HouseFloorDestination(schedule: $0)) },
                            liveCalendar: liveCalendar,
                            votingFeed: votingFeed,
                            userCoordinate: userCoordinate
                        )
                        if briefing.hasContent {
                            briefing
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden, edges: .top)
                                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                        }
                    }

                    ForEach(displayedBills) { bill in
                        NavigationLink(value: bill) {
                            BillRow(bill: bill)
                        }
                        // Pin the row separator to the leading edge so it
                        // spans the full width; otherwise SwiftUI insets it
                        // to align with the row's content and it only covers
                        // the right portion of the screen.
                        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                        .onAppear {
                            // Fire a bit before the true last row so the next
                            // page is ready before the user hits the bottom.
                            // Keyed to the full `bills` list, not the filtered
                            // one, so pagination keeps advancing the feed.
                            guard let index = bills.firstIndex(where: { $0.id == bill.id }) else { return }
                            if index >= bills.count - 3 {
                                Task { await onLoadMore?() }
                            }
                        }
                    }
                    if isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                        .listRowSeparator(.hidden)
                        .accessibilityLabel("Loading more bills")
                    }
                }
                .listStyle(.plain)
                // The pinned topic band is opaque; so is the bar over it.
                .solidTopBar()
                .overlay {
                    // A persisted topic that matches nothing in the current
                    // feed leaves the list empty — offer a way back to "All".
                    if displayedBills.isEmpty, selectedTopic == Self.followingFilter {
                        ContentUnavailableView {
                            Label("Nothing in Your Topics Yet", systemImage: "star")
                        } description: {
                            Text("None of the loaded bills are in a topic you follow.")
                        } actions: {
                            Button("Show All Bills") { storedTopic = "" }
                        }
                    } else if displayedBills.isEmpty, let selectedTopic {
                        ContentUnavailableView {
                            Label("No \(PolicyArea.localizedName(for: selectedTopic)) Bills", systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text("None of the loaded bills are tagged \(PolicyArea.localizedName(for: selectedTopic)).")
                        } actions: {
                            Button("Show All Bills") { storedTopic = "" }
                        }
                    }
                }
                // After the overlay, so an empty state centers in the list
                // below the band, as in Search.
                .safeAreaInset(edge: .top, spacing: 0) {
                    feedHeader
                }
                .refreshable {
                    await onRefresh?()
                }
            }
        }
        // Large, in the bar's row beside the glass buttons, like every tab
        // root, and fixed as the feed scrolls; a pushed bill gets the usual
        // inline title.
        .tabRootTitle("Bills")
    }

    /// The status banner and topic-filter chips that head the feed, pinned
    /// just under the bar as a top safe-area inset, like Search's filters, so
    /// they start where they stay. They were the list's section header while
    /// the title was a system large one (an inset covered where iOS laid it
    /// out), but a plain list pads 22pt above its first header and drops it
    /// once the header pins, so the chips jumped up on the first scroll.
    @ViewBuilder
    private var feedHeader: some View {
        VStack(spacing: 0) {
                // The empty-state below already surfaces `statusMessage`
                // itself, so the banner is only needed when there are bills
                // on screen for it to sit above.
                if let statusMessage, !bills.isEmpty {
                    FeedStatusBanner(text: statusMessage)
                }
                // Hidden until the feed carries at least two distinct topics,
                // so a single-chip (or empty) bar never shows.
                if availableTopics.count >= 2 {
                    HStack(spacing: 0) {
                        Button {
                            isTopicPickerPresented = true
                        } label: {
                            Image(systemName: followedTopicsStore.topics.isEmpty ? "star" : "star.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(followedTopicsStore.topics.isEmpty ? Color.secondary : Color.yellow)
                                // Padding, not a fixed frame, so the capsule
                                // grows with the glyph at larger text sizes.
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.12), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .padding(.leading)
                        .accessibilityLabel("Topics You Follow")

                        FilterChipRow(
                            items: filterItems,
                            label: filterLabel,
                            icon: { $0 == Self.followingFilter ? "star.fill" : PolicyArea.symbolName(for: $0) },
                            selection: topicBinding
                        )
                        // The star already supplies the leading gutter.
                        .padding(.leading, -8)
                    }
                    .padding(.vertical, 8)
                    .background(AppBar.fill)
                }
        }
    }

    /// Shown when the feed failed to load and there's nothing cached to fall
    /// back on. The system empty-state layout, so it matches Search and Saved.
    private var errorCollectingBills: some View {
        ContentUnavailableView {
            Label("Couldn't Load Bills", systemImage: "wifi.exclamationmark")
        } description: {
            if let statusMessage {
                Text(statusMessage)
            }
        } actions: {
            if let onRefresh {
                Button("Try Again") {
                    Task { await onRefresh() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

/// A thin banner shown above the feed when the most recent refresh failed or
/// returned nothing, so the user knows the bills below may be out of date.
private struct FeedStatusBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityHidden(true)
            Text(text)
                .font(.footnote)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.orange)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(AppBar.fill)
    }
}

/// A single row in the home feed: bill name as the title, summary as the description.
/// Also reused by `BillSearchView`, so results read identically to the feed.
struct BillRow: View {
    let bill: Bill

    /// Optional so the row still renders anywhere the store isn't injected
    /// (previews, the widget-style snapshots); it only adds the stance mark.
    @Environment(StancesStore.self) private var stancesStore: StancesStore?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StatusBadge(status: bill.status, chamber: bill.chamber, failedChamber: bill.failedChamber)
                    .layoutPriority(1)

                if bill.topics.isEmpty {
                    Spacer(minLength: 8)
                } else {
                    TopicPillStrip(topics: bill.topics)
                }

                // Kept at full size and laid out first so a wide topic strip
                // fades out before it ever reaches the date.
                // A quiet mark on bills the user has already weighed in on.
                if let stance = stancesStore?.stance(for: bill) {
                    Image(systemName: stance == .support ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                        .font(.caption)
                        .foregroundStyle(stance == .support ? .green : .red)
                        .layoutPriority(1)
                        .accessibilityLabel(stance == .support
                            ? Text("You support this bill")
                            : Text("You oppose this bill"))
                }

                Text(bill.latestActionDate, format: .dateTime.month().day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
            }

            Text(bill.displayName)
                .font(.headline)

            Text(bill.summary.replacingOccurrences(of: "\n", with: " "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A horizontal row of topic pills that takes the slack between the status
/// badge and the date. When the pills are wider than the available space they
/// overflow to the trailing edge and fade out, rather than pushing into (or
/// hiding) the date.
private struct TopicPillStrip: View {
    let topics: [String]

    var body: some View {
        // A hidden, single-character element drives the height (matching the
        // pills' font + vertical padding, so it scales with Dynamic Type) and
        // gives the strip a tiny minimum width. The real pills live in an
        // overlay so their width never forces the row wider or squashes the
        // status badge — anything past the trailing edge is clipped and faded.
        // The font/padding here must match the pills below, otherwise the mask
        // is shorter than the pills and clips them vertically. It's a Label (not
        // plain text) so the icon's height is accounted for.
        Label(" ", systemImage: "tag")
            .font(.caption)
            .padding(.vertical, 5)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                HStack(spacing: 6) {
                    ForEach(topics, id: \.self) { topic in
                        HStack(spacing: 4) {
                            Image(systemName: PolicyArea.symbolName(for: topic))
                                .accessibilityHidden(true)
                            Text(PolicyArea.localizedName(for: topic))
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.secondary.opacity(0.1), in: .capsule)
                        .fixedSize()
                    }
                }
            }
            .mask(
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 20)
                }
            )
        }
}

/// A colored pill describing where the bill is in the process, with the
/// chamber folded into a single label (e.g. "Introduced to the House"). A
/// defeated bill reads in red as "Failed in {chamber}" instead.
struct StatusBadge: View {
    let status: BillStatus
    let chamber: Chamber
    /// The chamber that voted the bill down, when it was defeated. Overrides the
    /// stage label and tint to a red "Failed in {chamber}" pill.
    var failedChamber: Chamber? = nil

    @Environment(\.colorScheme) private var colorScheme

    /// A brighter blue in dark mode, where the stock system blue reads too dark
    /// against the near-black feed background.
    private var blue: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.66, blue: 1.0) : .blue
    }

    private var label: String {
        if let failedChamber {
            return failedChamber.failedLabel
        }
        return status.displayLabel(chamber: chamber)
    }

    private var symbolName: String {
        failedChamber == nil ? status.symbolName(chamber: chamber) : "xmark.circle"
    }

    private var foregroundColor: Color {
        if failedChamber != nil { return .red }
        switch status.tint {
        case "blue": return blue
        case "green": return .green
        default: return .secondary
        }
    }

    private var backgroundColor: Color {
        if failedChamber != nil { return .red.opacity(colorScheme == .dark ? 0.18 : 0.1) }
        switch status.tint {
        case "blue": return blue.opacity(colorScheme == .dark ? 0.18 : 0.1)
        case "green": return .green.opacity(0.1)
        // Distinct gray for the fallback; systemGray5 reads too bright in dark
        // mode, so drop to the darker systemGray6 there.
        default: return colorScheme == .dark ? Color(.systemGray6) : Color(.systemGray5)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName)
                .accessibilityHidden(true)
            Text(label)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(backgroundColor, in: .capsule)
    }
}

#if DEBUG
#Preview {
    HomeFeedView(bills: SampleData.bills, politicaPlusStore: PoliticaPlusStore())
        .environment(BookmarksStore())
        .environment(StancesStore())
        .environment(FollowedTopicsStore())
}
#endif
