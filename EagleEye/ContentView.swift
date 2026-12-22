//
//  ContentView.swift
//  EagleEye
//
//

import StoreKit
import SwiftUI

/// The top-level tabs of the app.
enum AppTab: Hashable {
    case representatives
    case home
    case map
}

struct ContentView: View {
    @State private var selection: AppTab = .home
    @State private var store = RepresentativesStore()
    @State private var billsStore = BillsStore()
    @State private var mapData = MapDataStore()
    @State private var bookmarksStore = BookmarksStore()
    @State private var stancesStore = StancesStore()
    @State private var followedTopicsStore = FollowedTopicsStore()
    @State private var topicAlertNotifier = TopicAlertNotifier()
    @State private var floorAlertNotifier = FloorAlertNotifier()
    @State private var politicaPlusStore = PoliticaPlusStore()
    @State private var enactedLawsNotifier = EnactedLawsNotifier()
    @State private var repVoteNotifier = RepVoteNotifier()
    @State private var location = LocationManager()
    /// A bill referenced by the home screen widget's tap URL, forwarded to the
    /// home feed's navigation stack once the main tabs are showing.
    @State private var widgetDeepLinkedBill: LegislationRef?
    /// The Bioguide ID from an `eagleeye://representative` share link, forwarded
    /// to the "Your Reps" tab's navigation stack.
    @State private var deepLinkedRepresentativeID: String?
    /// Early-voting sites and drop boxes near the user, looked up only while a
    /// U.S. election is inside its ongoing window. Owned here because two tabs
    /// read it: the home briefing lists the nearest few, the map dots them all.
    @State private var votingFeed: VotingLocationFeed?

    /// Keys the voting-location lookup: a coarse coordinate while an election
    /// is ongoing, `nil` otherwise. Re-running on change means the sites fill
    /// in the moment the delegation resolves, not only on the next launch.
    private var votingLookupKey: String? {
        guard let coordinate = store.cachedCoordinate,
              ElectionDirectory.isElectionOngoing(forCountryID: "USA") else { return nil }
        return String(format: "%.2f,%.2f", coordinate.latitude, coordinate.longitude)
    }
    
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var hideOnboardingText = false
    @State private var dragOnboardingUp = false

    /// On every relaunch past the one-time onboarding, a trimmed-down replay of
    /// the onboarding slide-up briefly covers the screen while the home feed's
    /// first refresh runs, then slides away. Seeded in `init` from the persisted
    /// onboarding flag so it never flashes for brand-new users — they get the
    /// real onboarding instead.
    @State private var showLaunchCover = false
    @State private var launchCoverFade = false
    @State private var launchCoverDragUp = false

    /// The one-time "What's New" sheet for existing users (see `WhatsNew`).
    @State private var isWhatsNewPresented = false
    /// The screen explaining the new-law alerts (on by default) before iOS
    /// asks for notification permission, while it hasn't asked yet: after the
    /// welcome screen on first launch, or as the launch cover lifts for someone
    /// updating from a version that never asked.
    @State private var isAskingForNotifications = false
    /// Whether onboarding was already done when this launch began — i.e. this
    /// is an existing user, not someone who just finished onboarding.
    private let hadCompletedOnboardingAtLaunch: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview

    /// Spots each open of the app for `ReviewPrompt`.
    @State private var openTracker = ReviewPrompt.OpenTracker()
    /// The count of the current open while it should ask for a review, `nil`
    /// otherwise. Keys the delayed ask, so each open starts its own clock and
    /// leaving for the background cancels one still waiting.
    @State private var reviewAskingOpen: Int?

    /// Defaults to the map tab when an election is ongoing (see
    /// `ElectionDirectory`) so users land somewhere relevant to what's
    /// happening right now. The app only has delegation data for U.S.
    /// users, so "the user's country" is always "USA" here.
    init() {
        if ElectionDirectory.isElectionOngoing(forCountryID: "USA") {
            _selection = State(initialValue: .map)
        }
        #if DEBUG
        // `-DebugTab reps|home|map` opens on that tab, so a scripted simulator
        // run can screenshot a tab root without tapping the tab bar.
        let arguments = ProcessInfo.processInfo.arguments
        if let flag = arguments.firstIndex(of: "-DebugTab"), arguments.indices.contains(flag + 1) {
            switch arguments[flag + 1] {
            case "reps": _selection = State(initialValue: .representatives)
            case "home": _selection = State(initialValue: .home)
            case "map": _selection = State(initialValue: .map)
            default: break
            }
        }
        #endif
        let onboarded = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        _showLaunchCover = State(initialValue: onboarded)
        hadCompletedOnboardingAtLaunch = onboarded
        // Someone installing fresh gets the onboarding, not a changelog — and
        // must not be shown this edition on their *next* launch either.
        if !onboarded { WhatsNew.markSeen() }
    }

    var body: some View {
        ZStack {
            content
                .onOpenURL(perform: handleDeepLink)
                // Covered by the notification screen; keep VoiceOver off it.
                .accessibilityHidden(isAskingForNotifications)
                #if DEBUG
                // `-DebugOpenURL eagleeye://…` routes a deep link through the
                // normal handler at launch. `simctl openurl` raises a system
                // "Open in Politica?" prompt that a scripted run can't answer.
                .task {
                    let arguments = ProcessInfo.processInfo.arguments
                    if let flag = arguments.firstIndex(of: "-DebugOpenURL"),
                       arguments.indices.contains(flag + 1),
                       let url = URL(string: arguments[flag + 1]) {
                        handleDeepLink(url)
                    }
                }
                #endif

            if isAskingForNotifications {
                NotificationPromptView(onContinue: askForNotifications)
                    .background(.background)
                    .transition(.opacity)
            }

            if !hasCompletedOnboarding {
                onboardingView
            } else if showLaunchCover {
                launchCoverView
            }
        }
        .task {
            // If iOS hasn't asked about notifications yet, put the explainer
            // under the welcome screen or the launch cover so it's next.
            guard NotificationPromptView.mayShow(toExistingUser: hadCompletedOnboardingAtLaunch),
                  await LocalNotifications.isPermissionUndecided() else { return }
            // The answer normally takes milliseconds, but on a device still
            // finishing its first boot it can take a minute or more. Arriving
            // after the welcome screen or cover has gone, it would drop the
            // explainer over the location step or the tabs mid-use, so skip it
            // then: this runs again next launch, and saving a bill still asks.
            guard !hasCompletedOnboarding || showLaunchCover else { return }
            isAskingForNotifications = true
        }
        .sheet(isPresented: $isWhatsNewPresented) {
            WhatsNewView()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                // Returning to the foreground re-checks bookmarked bills and
                // new laws; the initial launch is already covered by `.task`.
                Task { await refreshBills() }
            case .background:
                // Ask iOS to wake us later so the same checks run while suspended.
                BillRefreshScheduler.scheduleAppRefresh()
            default:
                break
            }
        }
        // `initial` so the launch itself counts as an open.
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            noteOpen(enteringPhase: newPhase)
        }
        .task(id: reviewAskingOpen) {
            guard reviewAskingOpen != nil else { return }
            do {
                try await Task.sleep(for: ReviewPrompt.delay)
                // On a slow connection the launch cover is still sliding away
                // (its timeout is 4 s, then 1.5 s to leave). Wait it out, so
                // What's New, which it raises on leaving, is seen below.
                var waits = 0
                while showLaunchCover, waits < 8 {
                    try await Task.sleep(for: .milliseconds(250))
                    waits += 1
                }
            } catch { return }
            // Still behind the onboarding, the location prompt, the launch
            // cover or What's New? Let this open pass; the next one asks.
            guard isClearForReviewPrompt else { return }
            requestReview()
        }
    }

    /// Counts an open for `ReviewPrompt` and, from the third on, sets up the
    /// ask five seconds in. Going to the background drops an ask still waiting.
    private func noteOpen(enteringPhase phase: ScenePhase) {
        if phase == .background { reviewAskingOpen = nil }
        guard openTracker.isNewOpen(enteringPhase: phase) else { return }
        let count = ReviewPrompt.recordOpen()
        if ReviewPrompt.isEnabledInThisBuild, ReviewPrompt.shouldAsk(onOpen: count) {
            reviewAskingOpen = count
        }
    }

    /// Whether the main tabs are on screen with nothing of ours over them.
    private var isClearForReviewPrompt: Bool {
        hasCompletedOnboarding && !showLaunchCover && !isWhatsNewPresented && !isAskingForNotifications
            && (store.loadState == .loading || store.loadState == .ready)
    }

    @ViewBuilder
    private var content: some View {
        switch store.loadState {
        case .locating, .denied:
            LocationPromptView(
                isDenied: store.loadState == .denied,
                statusMessage: store.statusMessage,
                onRequestLocation: resolveLocation,
                onSubmitZIP: store.loadDelegation(forZIP:)
            )
            // No feed to wait on here — drop the launch cover right away so the
            // prompt is interactive instead of sitting behind it for the timeout.
            .onAppear(perform: dismissLaunchCover)
            #if DEBUG
            // `-DebugZIP 84005` resolves the delegation for that ZIP at launch,
            // so a scripted run reaches the main tabs (and caches a real
            // delegation for later launches) without typing into the prompt.
            .task {
                let arguments = ProcessInfo.processInfo.arguments
                if let flag = arguments.firstIndex(of: "-DebugZIP"),
                   arguments.indices.contains(flag + 1) {
                    await store.loadDelegation(forZIP: arguments[flag + 1])
                }
            }
            #endif
        case .loading, .ready:
            mainTabs
                .task {
                    // Stage 1 — the visible screen. Load the home feed of bills
                    // at normal priority (cached results first, then a refresh
                    // from the API) so the tab the user is looking at wins the
                    // main thread and the network.
                    await refreshBills()
                    // The feed is as fresh as it's going to get — slide the
                    // per-launch cover away (no-op if the timeout beat us here).
                    dismissLaunchCover()
                }
                .task(priority: .utility) {
                    // Stages 2 & 3 — warm the other tabs in the background at a
                    // lower priority so they fill in behind the home feed
                    // without competing for the main thread. Their heavy work
                    // (rep enrichment, boundary parsing, roster decoding) all
                    // runs off-main, so this never stutters the feed.
                    //
                    // Reps and map load concurrently: `refreshUsingCachedLocation`
                    // quietly refreshes the delegation from the saved coordinate
                    // (no-op with no cached location), and `prefetch` warms the
                    // map's boundaries and national rosters.
                    async let reps: Void = store.refreshUsingCachedLocation()
                    async let map: Void = mapData.prefetch()
                    _ = await (reps, map)
                    // With the delegation fresh, note any votes cast since the
                    // last look (a first sighting only records, never alerts).
                    await repVoteNotifier.checkForNewVotes(in: store.representatives)
                    // Both halves of the recap are fresh now; rewrite it.
                    await WeeklyRecap.reschedule(bills: billsStore.bills, representatives: store.representatives)
                }
                .task(id: votingLookupKey) {
                    // `refreshIfNeeded` serves its own cache while that cache
                    // is inside Google's 24-hour ceiling, so this is a no-op on
                    // most launches, and returns nil (dropping the card and
                    // the map's dots) once the data is older than we're
                    // allowed to show.
                    guard votingLookupKey != nil, let coordinate = store.cachedCoordinate else {
                        votingFeed = nil
                        return
                    }
                    #if DEBUG
                    // `-DebugVotingSites` seeds a made-up feed so the map's
                    // dots and the briefing card can be checked without a
                    // Google Civic key.
                    if ProcessInfo.processInfo.arguments.contains("-DebugVotingSites") {
                        votingFeed = SampleData.votingFeed(around: coordinate)
                        return
                    }
                    #endif
                    votingFeed = await VotingLocationStore.refreshIfNeeded(to: coordinate)
                }
        }
    }

    private var mainTabs: some View {
        TabView(selection: $selection) {
            // Left tab: the user's congressional delegation.
            Tab("Your Reps", systemImage: "person.2", value: .representatives) {
                RepresentativesView(
                    representatives: store.representatives,
                    governor: store.governor,
                    isLoading: store.loadState == .loading,
                    statusMessage: store.statusMessage,
                    missingHouseMember: store.missingHouseMember,
                    onSubmitZIP: store.loadDelegation(forZIP:),
                    onRefresh: refreshDelegation,
                    politicaPlusStore: politicaPlusStore,
                    deepLinkedRepresentativeID: $deepLinkedRepresentativeID,
                    mapData: mapData
                )
            }

            // Center tab: the home feed of bills in Congress.
            Tab("Bills", systemImage: "building.columns", value: .home) {
                HomeFeedView(
                    bills: billsStore.bills,
                    isLoading: billsStore.loadState == .loading,
                    statusMessage: billsStore.statusMessage,
                    isLoadingMore: billsStore.isLoadingMore,
                    onRefresh: refreshBills,
                    onLoadMore: billsStore.loadMore,
                    deepLinkedBill: $widgetDeepLinkedBill,
                    politicaPlusStore: politicaPlusStore,
                    votingFeed: votingFeed
                )
            }

            // Right tab: the district map.
            Tab("Map", systemImage: "map", value: .map) {
                DistrictMapView(
                    representatives: store.representatives,
                    userCoordinate: store.cachedCoordinate,
                    mapData: mapData,
                    politicaPlusStore: politicaPlusStore,
                    votingLocations: votingFeed?.locations ?? []
                )
            }
        }
        // Make the user's delegation available to bill detail screens so each
        // roll-call tally can surface their representatives' votes on top. The
        // House tally matches on Bioguide ID; the Senate roster has none, so it
        // matches on a state+surname key instead.
        .environment(\.userRepresentatives, store.representatives)
        .environment(\.userCoordinate, store.cachedCoordinate)
        .environment(\.userRepBioguideIDs, Set(store.representatives.compactMap(\.bioguideID)))
        .environment(\.userRepMatchKeys, Set(store.representatives.map {
            MemberVote.matchKey(
                state: $0.state,
                lastName: MemberVote.lastName(fromDisplayName: $0.name)
            )
        }))
        .environment(bookmarksStore)
        .environment(stancesStore)
        .environment(followedTopicsStore)
        // For `PremiumGate`, which reads it optionally.
        .environment(politicaPlusStore)
    }
    
    /// The blue diagonal gradient behind both the first-run onboarding and the
    /// per-launch loading cover.
    private var brandGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hue: 207 / 360.0, saturation: 1.0, brightness: 0.9),
                Color(hue: 213 / 360.0, saturation: 1.0, brightness: 0.25)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var onboardingView: some View {
        GeometryReader { geo in
            VStack(spacing: -2) {

                // TOP SECTION (80% of screen)
                ZStack(alignment: .bottom) {
                    // Moved the gradient here so it doesn't bleed behind the white section
                    brandGradient
                    
                    VStack(spacing: 24) {
                        Spacer()
                        
                        Text("Welcome to Politica")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .fontDesign(.serif)
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                            .accessibilityAddTraits(.isHeader)

                        // Feature List
                        VStack(alignment: .leading, spacing: 24) {
                            HStack(spacing: 16) {
                                Image(systemName: "person.2.fill")
                                    .font(.title2)
                                    .frame(width: 32)
                                    .accessibilityHidden(true)
                                Text("Meet your representatives")
                                    .font(.title3)
                                    .fontWeight(.medium)
                            }

                            HStack(spacing: 16) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.title2)
                                    .frame(width: 32)
                                    .accessibilityHidden(true)
                                Text("See if they vote your way")
                                    .font(.title3)
                                    .fontWeight(.medium)
                            }

                            HStack(spacing: 16) {
                                Image(systemName: "bookmark.fill") //alternative: "scroll.fill"
                                    .font(.title2)
                                    .frame(width: 32)
                                    .accessibilityHidden(true)
                                Text("Track individual bills")
                                    .font(.title3)
                                    .fontWeight(.medium)
                            }
                        }
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                        // This padding brings the list inward slightly so it's centered nicely under the title
                        .padding(.horizontal, 40)
                        
                        Spacer()
                        Spacer()
                        Spacer()
                        Spacer() //refactor this, 4 spacers seems unnecessary
                    }
                    .opacity(hideOnboardingText ? 0 : 1)
                    .offset(y: dragOnboardingUp ? (geo.size.height * 1.5) : 0)
                    
                    Image("CongressIconExtended")
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width)
                        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                        .scaleEffect(dragOnboardingUp ? 2.75 : 1.0, anchor: .bottom)
                        .accessibilityHidden(true)
                }
                .frame(height: geo.size.height * 0.85)
                
                // BOTTOM SECTION (Auto-fills the remaining 20%)
                ZStack(alignment: .top) {
                    VStack(spacing: -2) {
                        Color.white
                            .frame(height: geo.size.height * 0.15)

                        LinearGradient(
                            colors: [.white, .white.opacity(0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: geo.size.height * 0.5)
                    }
                    
                    Button(action: executeOnboardingTransition) {
                        HStack(spacing: 8) {
                            Text("Get Started")
                            Image(systemName: "arrow.forward")
                                .accessibilityHidden(true)
                        }
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 28)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .padding(.top, 4)
                    .opacity(hideOnboardingText ? 0 : 1)
                    .offset(y: dragOnboardingUp ? (geo.size.height * 1.5) : 0)
                }
                .clipped()
            }
            // Because the GeometryReader ignores safe areas, geo.size.height is the exact
            // total height of the phone display. Sliding up by this exact amount
            // perfectly clears the screen, revealing the app directly beneath it.
            .offset(y: dragOnboardingUp ? -(geo.size.height * 1.5) : 0)
        }
        .ignoresSafeArea()
    }
    
    private func executeOnboardingTransition() { //add timing curve
        Haptics.impact(.soft)
        withAnimation(.easeOut(duration: 0.6)) {
            hideOnboardingText = true
        }

        withAnimation(.easeInOut(duration: 0.9).delay(0.2)) {
            dragOnboardingUp = true
        }
        // Remove the layer once it is fully cleared.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            hasCompletedOnboarding = true
        }
    }

    /// A trimmed-down replay of the onboarding slide-up — same gradient, icon,
    /// and exit motion, but no feature list or button — shown on every relaunch
    /// to mask the initial home-feed refresh.
    private var launchCoverView: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                brandGradient

                VStack(spacing: 12) {
                    Spacer()
                    Text("Politica")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .fontDesign(.serif)
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                    ProgressView()
                        .tint(.white)
                    Spacer()
                    Spacer()
                }
                .opacity(launchCoverFade ? 0 : 1)
                .offset(y: launchCoverDragUp ? (geo.size.height * 1.5) : 0)

                Image("CongressIconExtended")
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width)
                    .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                    .scaleEffect(launchCoverDragUp ? 2.75 : 1.0, anchor: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .offset(y: launchCoverDragUp ? -(geo.size.height * 1.5) : 0)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            // Safety valve: never let a stalled network trap the user behind the
            // cover. `dismissLaunchCover` is idempotent with the refresh path.
            try? await Task.sleep(for: .seconds(4))
            dismissLaunchCover()
        }
    }

    /// Shows the system notification prompt, then moves on to the location
    /// step (or the tabs) whatever the answer.
    private func askForNotifications() async {
        await LocalNotifications.ensureAuthorized()
        withAnimation(.easeInOut(duration: 0.3)) {
            isAskingForNotifications = false
        }
        // Held back while the explainer was up (see `dismissLaunchCover`).
        presentWhatsNewIfDue()
    }

    /// Introduces this release's features to people who were already using the
    /// app, unless the notification explainer is up: then it waits its turn.
    private func presentWhatsNewIfDue() {
        guard !isAskingForNotifications,
              WhatsNew.shouldPresent(hadCompletedOnboardingAtLaunch: hadCompletedOnboardingAtLaunch) else { return }
        isWhatsNewPresented = true
    }

    /// Slides the per-launch loading cover up and off, then removes it. Safe to
    /// call more than once — whichever of the feed refresh or the timeout
    /// finishes first wins and later calls no-op.
    private func dismissLaunchCover() {
        guard showLaunchCover, !launchCoverDragUp else { return }
        withAnimation(.easeOut(duration: 0.4)) {
            launchCoverFade = true
        }
        withAnimation(.easeInOut(duration: 0.8).delay(0.1)) {
            launchCoverDragUp = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            showLaunchCover = false
            // Once the cover is gone and the feed is on screen, introduce this
            // release's features to people who were already using the app.
            presentWhatsNewIfDue()
        }
    }

    /// Refreshes the home feed, then checks whether any bookmarked bill's
    /// status changed or any bill newly became law since the last refresh,
    /// notifying the user if so.
    private func refreshBills() async {
        await billsStore.load()
        // Also re-fetches bookmarked bills that have dropped out of the feed, so
        // their tracking stays current even when they're no longer recent.
        await bookmarksStore.refresh(feedBills: billsStore.bills)
        // A bookmarked bill's changes are announced by the bookmarks store, so
        // the other two stand down for it rather than saying it again.
        let announced = bookmarksStore.announcedKeys
        await enactedLawsNotifier.checkForNewlyEnacted(in: billsStore.bills, coveredElsewhere: announced)
        await topicAlertNotifier.checkForMilestones(
            in: billsStore.bills,
            followedTopics: followedTopicsStore.topics,
            coveredElsewhere: announced
        )
        await checkFloorSchedule()
    }

    /// Alerts about tracked bills that are on this week's House floor schedule.
    /// Skipped without a fetch when nothing is tracked or the House is away.
    private func checkFloorSchedule() async {
        let tracked = bookmarksStore.bookmarkedKeys.union(stancesStore.records.keys)
        guard !tracked.isEmpty else { return }
        // Fetched whatever the calendar says: a schedule for this week means
        // the House meets this week, even one its calendar marks as away.
        let schedule = await HouseFloorService().schedule()
        let isHouseAway: Bool = {
            if case .recess = CongressCalendarDirectory.houseStatus(floorSchedule: schedule) { true } else { false }
        }()
        await floorAlertNotifier.check(
            schedule: schedule,
            trackedKeys: tracked,
            alreadyActedOn: Bill.keysTheHouseHasActedOn(in: billsStore.bills + bookmarksStore.bookmarkedBills),
            isHouseAway: isHouseAway
        )
    }

    /// Handles an incoming `eagleeye://` URL — the top-bill widget's tap target
    /// and the share links on bill and representative detail screens — switching
    /// to the relevant tab and pushing straight to that content's detail screen.
    /// The URL shapes are parsed by `AppDeepLink`.
    private func handleDeepLink(_ url: URL) {
        switch AppDeepLink(url: url) {
        case .bill(let reference):
            selection = .home
            widgetDeepLinkedBill = reference
        case .representative(let bioguideID):
            selection = .representatives
            deepLinkedRepresentativeID = bioguideID
        case nil:
            break
        }
    }

    /// Asks for the user's location, then loads their delegation. Stays on the
    /// location prompt (so the system permission dialog, when shown, has the
    /// prompt visible behind it) until the user answers it, then moves to the
    /// main tabs right away so the home feed can load while CoreLocation waits
    /// for a fix. Falls back to the location prompt if access is denied or no
    /// fix arrives.
    /// Pull-to-refresh and "Try Again" on Your Reps. With no saved US location
    /// (the first lookup failed, or happened abroad) there is nothing to
    /// refresh, so ask for the location again instead.
    private func refreshDelegation() async {
        if store.hasCachedLocation {
            await store.refreshUsingCachedLocation()
        } else {
            await resolveLocation()
        }
    }

    private func resolveLocation() async {
        do {
            try await location.requestAuthorizationIfNeeded()
            store.beginLocating()
            let coordinate = try await location.requestLocation()
            await store.loadDelegation(at: coordinate)
        } catch {
            store.locationAccessDenied()
        }
    }
}

#Preview {
    ContentView()
}
