# Politica — Agent To Do

Working file for auto-dev agents. Humans don't normally read this; be as technical as needed.

## How this file works
- Each `##` heading in the Features part matches a feature line in `TO DO.md` exactly (without the status text after " — ").
- Under a heading: ordered `- [ ]` / `- [x]` / `- [-]` tasks, nested as deep as needed, plus free-form `Notes:` bullets (context, file paths, gotchas).
- A task that can't start until a human task is done says so inline: `(needs 👤: <exact human task text>)`.
- A feature heading with only `Notes:` and no checkboxes hasn't been started. The agent that starts it writes the tasks.
- Everything under `# Reference` at the bottom is context only. Nothing there counts as a task.

## Project rules (carried over from the old TO DO.md)
- **Data accuracy gate:** no new countries until every feature in "🎯 Data accuracy & test coverage" is `- [x]`. Accuracy is the point, not coverage percentage: where a task says verify, check the value against the authoritative source, correct it, and say in the commit message which entries changed.
- **Language rule:** no legislature, foreign or domestic, is finished before its language is. A country ships with every one of its official languages in `knownRegions` and translated across *every* key in both String Catalogs (`EagleEye/Localizable.xcstrings`, `EagleEye/InfoPlist.xcstrings`). See `docs/InternationalExpansion.md` § "Definition of done for a region".
- Long-form design notes belong in a `docs/` file. When a feature is finished, also add a one-line entry to `docs/CompletedWork.md` (the project's shipped-work log).
- **New UI strings must be translated in the same piece of work.** `xcodebuild` never writes extracted strings back into the String Catalog (only the Xcode IDE does), so a headless session's new strings otherwise ship English-only and later fail `StringCatalogCoverageTests`. After a build, run `tools/xcstrings_merge.py list --derived-data <dd>` to see the new keys, write a translations JSON under `tools/translations/`, and `apply` it. A `String`-typed title parameter renders verbatim and is never extracted — take `LocalizedStringKey` (see `ProfileSection`).
- **Run tests with `-parallel-testing-enabled NO`.** With parallel testing on (the default), every `xcodebuild test` leaves a multi-GB cloned simulator in `~/Library/Developer/XCTestDevices`; on 2026-09-18 that folder had reached 69 GB across 96 clones and the disk filled completely mid-session. `xcrun simctl --set testing delete all` clears them.
- **Notifiers must re-read their persisted state at the top of every check.** The background refresh runs throwaway notifier instances *in the same process* as the app's long-lived ones; an instance that trusts what it loaded in `init` re-announces everything the background pass already did. And one event gets one alert: bookmarked bills belong to `BookmarksStore`, enactments to "New Law" (pass `BookmarksStore.announcedKeys` as `coveredElsewhere`, not `bookmarkedKeys` — a bill loses its bookmark the moment its enactment is announced). Save state *before* posting: posting suspends, and an overlapping refresh that reads the old state announces the change again.
- **A House district number means nothing without its Congress.** The Census Bureau's "current" layer moves to the next Congress's map weeks before those members take office, and states redraw mid-decade. Look a district up for the same Congress the roster came from (`CensusGeocoder.congressionalDistrict(at:congress:)` with `StateRoster.congress`), and never fill a gap with another district's member: `missingHouseMember` says why there isn't one. The map draws the bundled lines of its House roster's Congress (`CongressionalDistrictMap`, `MapDataStore.houseMembersOnDistrictMap`), and anything filed by district number (the district sheet's caches) is filed by that Congress or ACS edition too. `BundledDistrictLookup` answers first from the bundled lines, only 2.5 km or more inside a district (its margin is measured; re-measure it with new lines), and Census is asked otherwise. When the next Congress's map is due, re-run `tools/congressional_districts.py` and update `CongressionalDistrictMap`.
- **The Congress is worked out from the date** (`CongressService.currentCongress`), never written down. Anything that would be empty in a Congress's first weeks reads `recentCongresses(on:)`. Set `service.today` in tests so they don't change meaning in January.
- **Page Congress.gov lists to the end.** 250 is the most a page holds, the House takes more votes than that in a year, and the newest aren't on page one.
- **A bill's cached tally is its chamber's latest roll call, not necessarily a passage vote.** Filter with `CongressService.isSignificant(question:)` before comparing a vote to a stance — on a motion to table, Yea means the opposite.
- **Count days from the viewer's calendar day.** `ElectionDirectory` takes a `calendar:`; never take `startOfDay` of a raw `Date` in UTC (it ran a day ahead every U.S. evening).
- **`Representative.id` is a fresh UUID on every delegation refresh.** Hold selections by `comparisonKey` / `bioguideID`, never by `id`.
- A `NavigationLink(value:)` only works where that value type's `navigationDestination` is registered; `BillDetailView` and `RepresentativeDetailView` push `LegislationRef` and `RepresentativeRef`, so every stack that can show them (Home, Saved, Search, Your Reps, both map sheets) registers both. An `.environment` modifier must sit *outside* a `.sheet` for the sheet to inherit it.
- **Map tiers:** the map draws one tier at a time (`MapTierPolicy` decides; `DistrictMapRepresentable.applyTier` switches). Nothing that runs per frame in `mapViewDidChangeVisibleRegion` may do more than comparisons; a tier switch must stay well under 8 ms on the main thread (its DEBUG log prints the breakdown — `log stream --level debug --predicate 'subsystem == "Sawyer.EagleEye"'`). Showing an `MKOverlayRenderer` again (alpha 0 → 1) costs MapKit ~13 µs each and re-attaching pins creates views, so both come back nearest-the-viewport first and the rest a chunk per runloop tick. Any new map layer joins a tier rather than drawing at every zoom.
- **Dynamic Type:** no fixed `.frame(width:height:)` around text or SF Symbols — use `@ScaledMetric` or padding — and check new screens with `xcrun simctl ui <udid> content_size accessibility-large` (reset with `content_size large`). Rows with three or more columns need a stacked variant under `dynamicTypeSize.isAccessibilitySize` (see `CompareRow`, `BriefingVoteCard`).
- **Scripted simulator runs:** launch with `-KeepOnboardingState -hasCompletedOnboarding YES` to skip the DEBUG onboarding reset, `-DebugZIP 84005` to resolve (and cache) a real delegation for that ZIP without typing into the location prompt, `-DebugTab reps|home|map` to open on a given tab, `-DebugVotingSites` to seed made-up early-voting sites around the user (the map's dots and the briefing card, no Google Civic key needed), and `-DebugOpenURL "eagleeye://bill?congress=119&type=HR&number=5334"` to land on a screen without tapping (`simctl openurl` raises an "Open in Politica?" prompt a script can't answer). Under `-KeepOnboardingState` the notification explainer (`NotificationPromptView`) stays away unless launched with `-DebugNotificationPrompt`, and a simulator keeps a notification grant across reinstalls, so to see it again use a simulator that has never allowed Politica. DEBUG builds never ask for an App Store review unless launched with `-DebugReviewPrompt` (a DEBUG build always shows the system prompt, which would cover screenshots); with it, the real rule applies: five seconds into the third open and every open after (`ReviewPrompt`). For taps and typing on a simulator the desktop panel can't attach to, `idb_companion` is installed (`/opt/homebrew/bin`); `pip install fb-idb` in a scratch venv gives `idb ui tap/text/swipe --udid …`. New scroll-view screens should apply `.readableContentWidth()` to their content so they don't stretch on iPad.
- **UI conventions** are in `docs/UIConventions.md` (one fixed `.tabRootTitle(_:)` top on every tab root, pinned bands as a top safe-area inset, `cardBackground()` for every card, portraits 56pt in rows / 120pt on profiles with a thin party ring, party as a dot or ring never as tinted text, system `ContentUnavailableView` for empty and error states). Read it before adding a screen.
- As of 2026-09-03 there were 25 test files and 24 were foreign-legislature tests. `GovernorDirectory`, `ElectionDirectory`, `CountryLeaderDirectory`, `CountryPoliticalProfileDirectory`, `CountryFlagDirectory`, `RepresentativesStore`, `LegiScanService`, `StateLegislatorService`, `StateBillsStore` and `MarketPerformanceService` had zero (several have since been covered).

---

# Features

## LegiScan API key
- [x] `LegiScanAPIKey` configured in `EagleEye/Secrets.plist` (owner did this 2026-09-15)

## Germany & Australia API keys
- [x] Add `TheyVoteForYouAPIKey` to `EagleEye/Secrets.example.plist` with an explanatory comment like the existing `LegiScanAPIKey`/`BundestagDIPAPIKey` entries, so a fresh clone learns it's needed. (`BundestagDIPAPIKey` is already there.)
Notes:
- Both keys are unconfigured, so Germany's and Australia's feeds are dark in every build. The not-configured UI state already exists (see API key audit).
- Once the human adds the keys, live-check the Germany (Bundestag DIP) and Australia (TheyVoteForYou) members and bills screens load real data.

## API key audit + not-configured / failed / empty states
- [x] `docs/APIKeyAudit.md` inventory
- [x] LegiScan surfaces distinguish not-configured / request-failed / empty
- [x] Germany + Australia surfaces get a typed not-configured state
- [x] Silent-nil surfaces: MemberContactService, OpenFEC funders, five Census ACS sections

## RepresentativesStore tests (ZIP → district → member)
- [x] In-memory seams, injectable coordinate → state seam, URLProtocol-stubbed end-to-end tests

## Curated map directory tests + leader verification
- [x] Election, CountryFlag, CountryPoliticalProfile, CountryLeader directory tests; leaders content-verified

## Market performance snapshot verification + tests
- [x] Snapshot verified against index closes; `MarketPerformanceServiceTests`

## LegiScan service tests + state spot-checks
- [x] `LegiScanServicesTests` (12 cases) drives `LegiScanService`, `StateLegislatorService` and `StateBillsStore` end-to-end from fixtures shaped like the live API, over its own `URLProtocol` stub
- [x] Live spot-checks (2026-09-18) of OR, TX, NJ, NY, CA rosters and OR's master list, which found and fixed three defects (below)
Notes:
- **Chamber comes from the district code, not `role_id`.** LegiScan keeps "HD-###"/"SD-###" current but leaves `role_id` stale when a member changes chambers: it filed 8 of Oregon's 30 senators and 31 of New Jersey's 40 under the lower chamber. After the fix OR reads 60/30, NJ 80/40, TX 150/30 (one vacancy) — all matching the chambers' real sizes.
- **HTTP 200 + `"status":"ERROR"`** (bad/exhausted key, unknown state) used to decode as an empty master list, i.e. "this state passed no laws". It now throws `ServiceError.apiError`. The alert text echoes the caller's IP and full query string *including the API key* — only `LegiScanService.sanitized(_:)` output may be logged or shown.
- `signedLaws` applied `limit` before dropping unusable rows, so a malformed-date row could eat a slot. Session selection tie-breaks on `session_id` now (it depended on sort stability when sessions shared a year, as Texas's three 2025 sessions do).
- Known upstream limitation, not fixable here: a long session's roster is cumulative, so it can include members who have since left (NY showed 153/66 against 150/63 seats; TX's regular session still lists a departed senator — which is why the *newest* session is preferred).
- Swift Testing runs separate suites in parallel and `StubURLProtocol.handler` is process-wide; a new network-stubbing suite should use its own `URLProtocol` subclass, as this one does.

## LegislatureListStore tests
- [x] `LegislatureListStoreTests` pinning every `load(_:)` outcome

## UK, Canada, Ireland, Australia, Germany, Brazil, Netherlands, Sweden
Notes:
- Shipped. Details in `docs/CompletedWork.md`.

## Norway
- [x] `StortingService`, `nb` i18n, live-verified shapes + UI, county boundaries + map, hub block

## France
- [x] `AssembleeNationaleService` (nosdeputes.fr), `fr` i18n, live-verified shapes + UI, circonscription boundaries + map, hub block
Notes:
- `/deputes/enmandat/json` was live-empty (17th législature not ingested yet) and `/16/scrutin/{numero}/json` returned HTTP 500, so the per-deputy votes shape is an unverified best guess; documented in the service file header.

## Canadian French (fr-CA)
- [x] Back-filled 118 `fr` keys; added `fr-CA` to `knownRegions` and both catalogs

## Next country (after the data accuracy gate)
Notes:
- Do not start until every "🎯 Data accuracy & test coverage" feature in `TO DO.md` is `- [x]` (the owner blocked expansion on 2026-09-03 until then). If the gate isn't clear, this feature isn't workable.
- One country at a time, each on its own branch, working down the ranking in `docs/InternationalExpansion.md`. The Norway and France entries in the archive below are the template: service + models, i18n pass for every official language, live-verify response shapes, shared `LegislatureMembersView`/`LegislatureBillsFeedView`/`LegislatureListStore` UI (see `docs/InternationalLegislatureSharedComponents.md`), boundary GeoJSON + loader + tests, map overlay/tap, hub block, docs + full test run.
- `git stash` has an old "France scaffold WIP" entry; France has since shipped, so it's stale.

## Bill stances (Support / Oppose) + "Votes Your Way" alignment scores
- [x] `StancesStore` (UserDefaults `billStances.v1`), `AlignmentCalculator`, `BillStanceCard`, `AlignmentSection`/`AlignmentRing`, ring on `RepresentativeRow`, "Your Stances" segment in `SavedBillsView`, stance mark on `BillRow`
Notes:
- Only passage votes are ever compared: `keyVotes` are pre-filtered by `CongressService.isSignificant`, and a bill's cached tally is its passage roll call. Don't feed procedural votes in — a Yea on a motion to table means the opposite.
- Senate tallies carry LIS IDs, so senators match on `MemberVote.matchKey` (state + surname); House on Bioguide ID.
- Stance labels use keys `stance.support` / `stance.oppose`. The plain `"Support"` key is the Settings customer-support header and translates differently.

## Your Scorecard screen + shareable image
- [x] `ScorecardView`, `ScorecardEntryCard` (top of Your Reps), `ScorecardShareCard` via `ImageRenderer`
Notes:
- `ImageRenderer` draws one synchronous frame, so portraits are fetched from `ImageCache` first and passed in as `UIImage`s.

## Contact Your Reps sheet with stance-aware call scripts
- [x] `ContactScript` (pure, tested), `ContactRepsSheet`, `userRepresentatives` environment value

## Home briefing strip (election countdown + how your reps voted)
- [x] `HomeBriefingView`, `ElectionDirectory.nextElection` / `daysUntil`, `Election.displayDate`
Notes:
- Election dates are stored as midnight UTC. Always format `displayDate`, never `date`, or U.S. devices show the day before.

## On-device "Explain in Plain English" for bills (iOS 26+)
- [x] `BillExplainer` + `BillExplanationCache`, `BillExplainerCard`
Notes:
- Uses `SystemLanguageModel(guardrails: .permissiveContentTransformations)`; the default guardrails refuse bills with sensitive subject matter. Permissive mode is string-output only, which is why the reply is a SUMMARY/POINTS/AFFECTS text layout parsed by `BillExplainer.parse` rather than `@Generable` guided generation. Don't switch back to guided generation.
- The instructions restrict the model to restating the supplied CRS summary. Keep it that way — no "arguments for/against", no predictions.

## "Your rep voted" notifications + notification settings
- [x] `RepVoteNotifier`, `NotificationCategory`, Settings › Notifications, background refresh hook

## Recent Record card, collapsible bill summaries
- [x] `VotingRecordSummaryView`, `CollapsibleSummary`

## Election Countdown widget (Home + Lock Screen)
- [x] `ElectionCountdownWidget`; `Election.swift` + `ElectionDirectory.swift` added to the widget target
Notes:
- The widget target lists its sources explicitly in `project.pbxproj` (it is not a synchronized folder), so a new widget file or shared model needs a PBXBuildFile + PBXFileReference + group + Sources-phase entry.

## After 1.1: decide whether Politica+ comes back, and with what
- [x] Build the switch: `PremiumFeature` (one `requiresPoliticaPlus` table, all `false`), `PremiumGate` / `LockedFeatureCard`, `PoliticaPlusStore` injected into the environment, entry points wrapped
Notes:
- **Parked for 1.1 (owner, 2026-12-20).** `PoliticaPlusStore.isOffered = false` opens every gate, hides the Settings section and the privacy policy's StoreKit row, and keeps the store from contacting the App Store. Don't flip it unasked. Before it goes back to `true`: the paywall's benefit list still promises other legislatures and the world map, which are parked too; `PoliticaPlusPaywallView.privacyPolicyURL` is still an example.com placeholder; `docs/AppStoreListing.md` says the app is free; and the privacy policy's "What Stays on Your Device" no longer lists the purchase status.
- The decision itself is the owner's; see `TO DO_human.md`. Don't flip a feature to `true` without being told to. When told to: flip it, add a `benefitRow` to `PoliticaPlusPaywallView.benefitList` (translated), and update `PremiumFeatureTests.featuresThePaywallNames`.
- A new gateable feature gets a case in `PremiumFeature` and a `PremiumGate(feature:)` (or an `isAvailable(with:)` check) at every entry point. Stances and Contact Your Reps are intentionally not in the enum.
- To see a locked state in a DEBUG build: `xcrun simctl spawn <udid> defaults write Sawyer.EagleEye debugUnlocksEverything -bool NO` (delete the key afterwards).

## "Your Reps' Votes" widget
- [ ] Mirror the delegation (names, party, latest `keyVotes`) into the shared App Group container whenever `RepresentativesStore` saves its cache, and add a `RepVotesWidget` (small/medium + accessoryRectangular) that reads it. (needs 👤: Add an App Group (e.g. `group.Sawyer.EagleEye`) to both the Politica app and the PoliticaWidgetExtension in Signing & Capabilities. The widget can't read the app's saved delegation without it, and an entitlement change needs your Apple Developer account.)

## Real-device checks for the auto-dev2 features
Notes:
- Human-only; see `TO DO_human.md`. If a check turns up a defect, add the fix as a task here.

## App Store listing for the auto-dev2 release
Notes:
- Draft is in `docs/AppStoreListing.md`; the rest is the owner's (App Store Connect). Keep the draft in step if a feature it names is cut or gated.

## Localize the widget extension
- [x] `EagleEyeWidget/Localizable.xcstrings` registered in the widget target's Resources phase, 30 keys × 8 locales, covered by `StringCatalogCoverageTests.widgetCatalogCoversEveryShippedLocale`
Notes:
- Shared model code compiled into the widget (`Bill.swift`'s status labels) resolves strings against the *widget's* bundle, so any localized string added to a shared file must be added to both catalogs. Merge with `tools/xcstrings_merge.py apply --target PoliticaWidgetExtension --catalog EagleEyeWidget/Localizable.xcstrings …`.
- The widget display names/descriptions are `LocalizedStringKey`s in `Localizable`, so no separate `InfoPlist.xcstrings` was needed.

## Compare two members side by side
- [x] `MemberComparison` (bill-keyed shared votes, agreement %, splits) + `CompareMembersView`, reached from Your Scorecard
Notes:
- Limited to the user's delegation, whose profiles `RepresentativesStore` has already enriched. Comparing arbitrary members from the map roster would need both enriched on demand first (`CongressService.enrichedProfile`).
- Not linked from `RepresentativeDetailView`: that screen is also presented from map sheets whose navigation stacks don't register `CompareDestination`.

## Bill History timeline (milestones + full action record)
- [x] `BillTimeline` / `BillAction`, `CongressService.billTimeline`, `BillTimelineSection`, cached in `BillDetailCache`
Notes:
- Congress.gov reports most events twice: the chamber's procedural entry and the Library of Congress's one-line summary (`sourceSystem.name == "Library of Congress"`). The LoC entries are the milestones; everything else shows only under "Show All N Actions".
- `BillDetailCache` now memoizes its decoded dictionaries in memory. The vote store holds a full roster per bill, and alignment scoring reads it several times per render.

## Find a Member: search all of Congress by name, state or party
- [x] `MemberSearch` (pure, tested) + `MemberSearchView`, reached from the magnifying glass on Your Reps
Notes:
- Runs over `MapDataStore`'s `NationalHouseDirectory` / `NationalSenateDirectory`, which the launch prefetch already warms and caches — no requests of its own. A result opens the normal `RepresentativeDetailView`, which enriches sparse roster members on demand, so alignment scores work for any member.
- The rosters carry `state` as a code for some members and a full name for others; `MemberSearch.searchText` indexes both.

## Bill sponsors, cosponsor party split, full-text + CBO links
- [x] `BillSponsorship` / `BillBacker`, `CongressService.billSponsorship`, `BillSponsorsSection`, cached in `BillDetailCache`
Notes:
- Two requests per bill (`bill/{c}/{t}/{n}` and `…/cosponsors?limit=250`), fired in parallel; a failed cosponsor list degrades to Congress.gov's count alone. Withdrawn cosponsors (`sponsorshipWithdrawnDate`) are excluded.
- Backer rows link by `RepresentativeRef`; any navigation stack that can show `BillDetailView` must register `.navigationDestination(for: RepresentativeRef.self)` (Home, Saved Bills and Your Reps do).

## Follow topics: "Following" feed filter + milestone alerts
- [x] `FollowedTopicsStore`, `FollowedTopicsView` (star beside the feed's chips), "Following" chip, Follow toggle on a bill's topic pill, `TopicAlertNotifier` + `NotificationCategory.followedTopics`
Notes:
- Alerts fire only for passed-a-chamber / to-president / enacted, never for introductions or committee referrals (hundreds a week). Every bill's stage is recorded whether or not its topic is followed, so following a topic later can't replay history.
- The "Following" chip is a sentinel item (`HomeFeedView.followingFilter`) in the same `FilterChipRow` as the real topics; it only appears once something is followed.
- The background refresh reads `FollowedTopicsStore.storedTopics()` straight from UserDefaults — it has no live store.

## What's New sheet
- [x] `WhatsNew` + `WhatsNewView`, presented once per edition after the launch cover clears
Notes:
- To announce a release, bump `WhatsNew.edition` and edit `WhatsNew.highlights`. Brand-new users never see it (onboarding is their intro, and `ContentView.init` marks the edition seen for them). DEBUG builds reset onboarding every launch, so it only shows under `-KeepOnboardingState`.

## Weekly recap notification
- [x] `WeeklyRecap` / `WeeklyRecapContent`, `NotificationCategory.weeklyRecap`, rescheduled from the foreground and background refresh
Notes:
- There is no server, so the app keeps exactly one pending notification (identifier `weeklyRecap`, Sunday 18:00 local) and rewrites it with fresh counts on every refresh; an empty week sends nothing. It never prompts for notification permission on its own — it only schedules once notifications are already authorized.

## Show when Congress is in recess
- [x] `CongressCalendarDirectory` (curated, tested) + `CongressRecessCard` in the home briefing
Notes:
- Owner's idea (2026-09-18). No API exists for the congressional calendar. The Senate publishes its *absences* (ranges); the House publishes the days it *meets* — so the two are modeled differently, and a House gap of ≤ 3 days between session days counts as a weekend, not a recess.
- Hard rule: nothing inferred. Each chamber has a verified window; outside it the status is `.unknown` and the card says nothing. The card never claims "in session today" — neither calendar says which days of a legislative period a chamber actually sits.
- All day math is in `America/New_York`.

## On the House floor this week (live from the Clerk's feed)
- [x] `HouseFloorService` / `HouseFloorScheduleParser` / `HouseFloorMeasure`, `HouseFloorView`, `HouseFloorBriefingRow`
Notes:
- Source: `https://docs.house.gov/floor/Download.aspx?file=/billsthisweek/<yyyyMMdd>/<yyyyMMdd>.xml`, keyed by the week's Monday (Eastern). Public domain, fully live — nothing curated. A week with no schedule returns an **HTML page with HTTP 200**, so the parser requires a `<floorschedule>` root.
- Labels like "Senate amendments to H.R. 5334" resolve to the underlying measure; items with a `remove-date` are dropped. The Senate publishes no equivalent feed.
- `FloorAlertNotifier` alerts once per scheduled week when a bookmarked or stance-taken bill is on the schedule ("Coming to a House vote this week"), under the Saved-bills switch; skipped entirely — no fetch — when nothing is tracked or the House is away. The home stack also publishes `houseFloorBillKeys` so `BillDetailView` can flag a scheduled bill.
- The briefing row is a `Button` that appends to the feed's `NavigationPath`, not a `NavigationLink`: nested in a List row that also holds other tappable content, a link drew a second chevron and didn't fire.

## Congress calendar for 2027
- [ ] Optional precision upgrade: transcribe the Majority Leader's 2027 House calendar into `CongressCalendarDirectory.houseSessionDays` once published (usually December). The Senate needs nothing — `CongressCalendarLive` reads `senate.gov/legislative/<year>_schedule.xml` itself — and without this the House side still runs off its house.gov fallback. (needs 👤: Save the 2027 House calendar PDF from majorityleader.gov to Downloads and tell auto-dev — the site serves it as a file download, which an agent can't fetch on its own.)
Notes:
- `CongressCalendarTests.curatedHouseCalendarStillCoversToday` starts failing on 2027-01-01 as the nudge. The app keeps working either way.
- The house.gov fallback only sees the months around today and knows district-work days, not which weekdays the House actually sits — hence "optional but better".

## Stances + scores for state legislators
Notes:
- Not started. `StateBillDetailView` has no stance card and LegiScan roll calls aren't wired into `AlignmentCalculator`. Would need a state-bill key scheme in `StanceRecord` and a LegiScan roll-call fetch.

## Shared member detail view for all legislatures
Notes:
- Not started. Collapse the near-verbatim `*MemberDetailView` files (UK / Canada / Ireland / Australia / Germany / Brazil / Netherlands / Sweden / Norway / France) into one `LegislatureMemberDetailView` generic driven by a per-country config: header (name / initials / `roleDescription` / `partyColor`), an ordered `[LegislatureInfoRow]` of `(title, systemImage, value?)`, an optional `publicProfileURL`, and the `MemberShareLink` metadata.
- The `infoSection` / `officialProfileSection` helpers and the private `String.nonEmptyValue` extension are copy-pasted identically across every file (diff `SwedenMemberDetailView` vs `NorwayMemberDetailView` — only field names differ). Keep tiny per-country adapters that build the row list; delete the bodies. Reference `docs/InternationalLegislatureSharedComponents.md`.

## Shared bill detail view for all legislatures
Notes:
- Not started. Same for the ~10 `*BillDetailView` files: a shared `LegislatureBillDetailView` generic carrying the identical `shown`-vs-`row` detail-refetch-on-`.task` pattern (via `LegislatureListStore.detail` / a `billDetail` fetch closure) and an ordered info-row list, parameterized per country. Each file re-implements the same `ScrollView` + `infoRow` scaffold and `.task` refetch with only field-name and `service` differences (diff `SwedenBillDetailView` vs `NorwayBillDetailView`).

## Project review for new tasks
- [ ] Standing task — NEVER check this off. Only pick it when nothing above it in `TO DO.md` is workable. Look at the project from a fresh angle each time (code quality/tech debt, UX polish, missing features vs competitors, accessibility, performance, monetization, localization gaps, App Store positioning — vary the angle across picks), then add 1–3 new concrete, actionable features: a one-line `- [ ]` entry in the right `TO DO.md` section (above ♾️ Standing) plus a Notes-only section here with the detail. Record which angle you used below so the next pick varies it. Leave this task `- [ ]` and the roadmap line `- [~] Project review for new tasks — 🤖 agent`.
Notes:
- Last angle used: per-country view duplication (produced the two shared detail view features).

---

# Reference

## Archive — the pre-split TO DO.md (2026-09-15)
The TO DO.md as it was before the three-file split. Checkboxes were rewritten to "(done)" / "(was open)" etc. Every open item was moved into `TO DO.md`, the Features sections above, or `TO DO_human.md`.

### To Do

**Open tasks only.** Finished work lives in `docs/CompletedWork.md`; the detail for any
finished task is in its commit.

Conventions — keep this file short:
- One line per task, imperative. No completion essays: when you finish something, mark it
  `- [x]`, then move that line into `docs/CompletedWork.md` in the same commit and delete it
  from here. What you did and how goes in the commit message, not in this file.
- `- [ ]` todo · `- [~]` in progress, decomposed into indented subtasks · `- [-]` blocked
  (one short clause saying why).
- Long-form design notes belong in a `docs/` file, linked from the task line.
- A country is not `- [x]` until every one of its official languages is in `knownRegions`
  **and** carries a translation for *every* key in both String Catalogs — see
  `docs/InternationalExpansion.md` § "Definition of done for a region".

---

#### Data accuracy & test coverage

**Gate: no new countries until every task in this section is `- [x]`.** The international
builds each shipped with service + boundary tests; the U.S. core they were modelled on has
almost none, and every hand-curated directory in the app is unverified. As of 2026-09-03
there are 25 test files and 24 of them are foreign-legislature tests — `GovernorDirectory`,
`ElectionDirectory`, `CountryLeaderDirectory`, `CountryPoliticalProfileDirectory`,
`CountryFlagDirectory`, `RepresentativesStore`, `LegiScanService`, `StateLegislatorService`,
`StateBillsStore` and `MarketPerformanceService` have zero. Accuracy is the point here, not
coverage percentage: where a task says verify, check the value against the authoritative source
and correct it, and say in the commit message which entries changed.

**And no legislature — foreign or domestic — is finished before its language is.** A country
ships with every one of its official languages translated across *every* key in both String
Catalogs, not just the keys the previous pass happened to cover. Full rule in
`docs/InternationalExpansion.md` § "Definition of done for a region".

- (done) Configure a LegiScan API key. `EagleEye/Secrets.plist` carries `CensusAPIKey`,
  `CongressGovAPIKey` and `OpenFECAPIKey` but no `LegiScanAPIKey`, so every LegiScan-backed
  surface is silently empty in every build: a governor's "Laws Passed" (reported live as
  "nothing loads for Tina Kotek"), the state legislator roster, and the state bill feed.
  Free key at https://legiscan.com/legiscan → add as `LegiScanAPIKey` in `Secrets.plist`.
  Blocked: account registration is a human step. Nothing below that touches state-level
  data can be verified until it lands.
- (was blocked) Configure the other two missing API keys. `BundestagDIPAPIKey` (Bundestag DIP, free
  published key) and `TheyVoteForYouAPIKey` (Australia roster) are both unconfigured, so
  Germany's and Australia's feeds are dark in every build the same way LegiScan's are —
  two of the nine "shipped" countries render empty. `TheyVoteForYouAPIKey` is not even
  listed in `Secrets.example.plist`, so a fresh clone has no way to learn it is needed.
  Blocked: both need a human to register. Add both to the example plist regardless.
- (done) Audit the data sources themselves, not just the data. For each of the 11 services
  using the `apiKeyPlaceholder` pattern, record in `docs/` which key it needs, whether that
  key is configured, and exactly what the user sees when it is not. Three are currently dark
  (LegiScan, Bundestag DIP, TheyVoteForYou) and all three fail the same way: the error is
  swallowed and an empty state is rendered as though the data were genuinely absent. Make
  every one of them distinguish not-configured / request-failed / genuinely-empty, the same
  fix as the `GovernorDetailView` task above.
  - (done) Inventory half: `docs/APIKeyAudit.md` — every `apiKeyPlaceholder`-pattern service
    surface (plus the parallel `CensusAPIKey` ACS lookups), the key each needs, whether it
    is configured in `Secrets.plist`, the exact not-configured behavior, and whether the
    surface already distinguishes not-configured / request-failed / genuinely-empty.
  - (done) LegiScan surfaces: teach `StateBillsStore` + `StateLegislatorsStore` (and the
    empty/error slots in `StateBillsFeedView` / `StateLegislatorsView`) to distinguish
    not-configured / request-failed / genuinely-empty, mirroring the `GovernorDetailView`
    fix. New strings translated across all six catalog languages (`de`/`es`/`nl`/`pt-BR`/`nb`/`sv`).
  - (done) Germany + Australia surfaces: give `LegislatureListStore` (or its callers) a typed
    "not configured" state so `LegislatureMembersView` / `LegislatureBillsFeedView` drop the
    misleading "Try Again" button and say "needs an API key" instead of "No members found";
    `.billsSourceUnavailable` gets its own "no source exists" copy. Strings across all six
    catalog languages.
  - (done) Silent-`nil` surfaces: `MemberContactService`, `OpenFECService` funders, and the
    five `CensusAPIKey` ACS sections — distinguish not-configured from request-failed so the
    empty section is explainable. Then flip the parent to `- [x]`.
    - (done) `MemberContactService.officeInfo`: throw a typed `ServiceError.missingAPIKey`
      when the Congress.gov key is absent, distinct from returning `nil` on request
      failure, and give `RepresentativeDetailView` a `contactLoadFailure` state +
      not-configured / request-failed note in the (otherwise hidden) contact section,
      mirroring `GovernorDetailView.lawsLoadFailure`. New strings across all six catalog
      languages (`de`/`es`/`nl`/`pt-BR`/`nb`/`sv`).
    - (done) `OpenFECService` funders: `RepresentativeDetailView`'s Money tab already gates
      on `financeService.isConfigured` — surface an explicit "add an OpenFEC API key" note
      in place of the omitted PAC / individual funders sections, distinct from the existing
      "data unavailable" request-failure copy. Strings across all six catalog languages.
    - (done) Five `CensusAPIKey` ACS sections (`DistrictPopulationService`,
      `StatePopulationService`, `DistrictIndustryService`, `StateIndustryService`,
      `DistrictDemographicsService`): throw `ServiceError.missingAPIKey` instead of
      `guard CensusAPIKey.isConfigured else { return nil }`, thread a typed not-configured
      flag through the five directories to `DistrictMapSheets` / the state sheet, and
      render a one-line "needs a Census API key" note where the section would be. Strings
      across all six catalog languages. Then flip the parent (and grandparent) to `- [x]`.
- (done) Add `RepresentativesStoreTests` for the ZIP → coordinate → district → member chain
  against fixtures, including the failure paths: unknown ZIP, geocoder miss, district with
  no seated member, and the at-large states (AK, DE, ND, SD, VT, WY).
  - (done) Cover the in-memory seams available today: `delegation(from:district:)` (exact
    district match; no-seated-member and geocoder-miss both name nobody (changed 2026-12-20,
    they used to fall back to the lowest-numbered district); the six at-large states AK/DE/ND/SD/VT/WY seat their lone `district: nil` House
    member for any district-lookup result; senators always included; senators-first then
    by-district ordering; empty roster), plus `loadDelegation(forZIP:)` input validation and
    the `beginLocating()` / `locationAccessDenied()` state transitions.
  - (done) Extract an injectable coordinate → state seam (protocol wrapping
    `CLGeocoder.reverseGeocodeLocation`) on `RepresentativesStore`, defaulting to the live
    impl, so `loadDelegation(at:)` can run in tests without CoreLocation.
  - (done) Add a `URLProtocol` stub to the test target and drive `loadDelegation(at:)`
    end-to-end against fixtures via the coordinate → state seam + stubbed `CongressService` /
    `CensusGeocoder` sessions: coordinate → state → district → delegation happy path,
    geocoder miss (nil district → no House member, `missingHouseMember` says why), state-resolution failure
    (sets `statusMessage`, keeps the cached delegation on a silent refresh), and the
    missing-API-key path. Then flip the parent to `- [x]`.
- (done) Add tests for the four curated map directories (`ElectionDirectory`,
  `CountryLeaderDirectory`, `CountryPoliticalProfileDirectory`, `CountryFlagDirectory`):
  every country ID resolves against `Resources/WorldBoundaries.json`, no duplicate or empty
  entries, every date parses. Then verify the *content* — leaders change; check each named
  head of government is the sitting one and correct any that aren't.
  - (done) `ElectionDirectoryTests`: every key resolves against `WorldBoundaries.json`, each
    `Election.countryID` matches its key, non-empty office/summary/per-country list, no
    duplicate office+date, dates sane and chronologically ordered, and the
    `ongoingElection` / `isElectionOngoing` 30-day-window logic.
  - (done) `CountryFlagDirectoryTests`: every mapped ID resolves against `WorldBoundaries.json`,
    ISO 3166-1 alpha-2 codes unique and well-formed, the documented exclusions absent, and
    `flagEmoji` round-trips to a pair of regional-indicator scalars.
  - (done) `CountryPoliticalProfileDirectoryTests`: every key resolves against
    `WorldBoundaries.json`, key == `countryID`, all four prose fields non-empty, no dup.
  - (done) `CountryLeaderDirectoryTests`: every key resolves against `WorldBoundaries.json`,
    key == `countryID`, name/title non-empty, the documented dependent-territory exclusions
    absent, and every distinct `title` carries a `Localizable.xcstrings` key.
  - (done) Content-verify `CountryLeaderDirectory`: check each named head of state/government
    against an authoritative source, correct any drift (note which entries changed in the
    commit), bump `lastVerified`, then flip the parent to `- [x]`.
- (done) Verify `MarketPerformanceService`'s hand-curated year-end snapshot against actual
  index closes and add `MarketPerformanceServiceTests` alongside the existing
  `EstimatedPortfolioReturnCalculatorTests`.
- (was open) Once the LegiScan key lands: add `LegiScanServiceTests`, `StateLegislatorServiceTests`
  and `StateBillsStoreTests` against recorded fixtures, then spot-check a handful of states
  (start with OR, the reported one) that the roster and the "Laws Passed" list match the
  legislature's own site.
- (done) Add `LegislatureListStoreTests` for the shared generic `LegislatureListStore<Item>`
  (`Services/Common/`) — the load holder behind every international members roster and bill
  feed, currently with zero direct coverage. Inject a fake fetch closure + a fake
  `LegislatureLoadDiagnosable` error and pin every `load(_:)` outcome: success populates
  `items` and leaves `loadFailure`/`statusMessage` nil; `isMissingAPIKey` → `.notConfigured`;
  `isSourcePermanentlyUnavailable` → `.sourceUnavailable`; any other throw → `.requestFailed`
  with `statusMessage == error.localizedDescription`; a failed refresh empties `items` (the
  deliberate divergence from `RepresentativesStore`/`StateBillsStore`, which retain their
  cache — pin it so a future change is a choice); `isLoading` clears via the `defer`; and
  `detail(_:)` returns `nil` on a throw.
#### International expansion

- (was blocked) Ship Politica for one more country at a time, each on its own branch, working down
  the ranking in `docs/InternationalExpansion.md` (UK / Canada / Ireland / Australia /
  Germany / Brazil / Netherlands / Sweden / Norway are done). BLOCKED 2026-09-03 at the
  user's request: no further countries until "Data accuracy & test coverage" above is
  clear. The France scaffold that was in flight is in `git stash` ("France scaffold WIP").
  Flip back to `- [~]` to resume.
  - (done) Next country: Norway — the doc's #8 pick (the other half of "Sweden / Norway";
    `data.stortinget.no/eksport` — a mature, keyless, fully-documented open-data API for the
    unicameral Storting covering representatives (`/dagensrepresentanter`) + cases/bills
    (`/saker`, `/sak`) + votes (`/voteringer`, `/voteringsresultat`), all JSON via
    `?format=json`; small but exceptionally civically-engaged market with a long open-data
    tradition). Mirrors the completed Sweden build one section up. MODEL-FIT NOTE: the
    Storting's 169 seats are filled by party-list PR across 19 multi-member electoral
    districts (valgdistrikter) coinciding with the pre-2020 counties (fylker) — no
    single-member districts — so (like Brazil / the Netherlands / Sweden) the map subtask
    draws the counties/valgdistrikter as a context layer, not constituencies, and there is
    no single-member seat to resolve on tap. The Storting has been formally unicameral since
    2009 (Odelsting/Lagting split abolished), so like Sweden there is no deferred upper
    chamber. Norwegian-language market, so an `nb` i18n pass is one of the subtasks.
    - (done) Scaffold a `StortingService` + models (members, bills, votes) hitting the Storting
      open-data API (`data.stortinget.no/eksport`: `/dagensrepresentanter` for members,
      `/saker` + `/sak` for bills, `/voteringer` + `/voteringsresultat` for votes),
      mirroring `RiksdagService` / `TweedeKamerService`. No UI wiring.
    - (done) `nb` (Norwegian Bokmål) i18n pass: add an `nb` String Catalog translation of the
      app's own UI chrome (labels / onboarding / section headers), mirroring the completed
      `de` / `pt-BR` / `nl` / `sv` i18n subtasks (the member/bill *content* already comes
      back in Norwegian from the API). Add `nb` to `knownRegions` in `project.pbxproj` and an
      `nb` `stringUnit` to every key in `EagleEye/Localizable.xcstrings` +
      `EagleEye/InfoPlist.xcstrings` that already carries `es`/`de`/`pt-BR`/`nl`/`sv`,
      following those conventions (informal address, `lovforslag` / `proposisjon` for
      legislative "bill", `postnummer` for ZIP, proper-noun provider/licence strings left
      verbatim). May need human input on wording nuance.
    - (done) Live-verify the Storting `/dagensrepresentanter`, `/saker`, `/sak`, `/voteringer`,
      and `/voteringsresultat` response shapes against real `?format=json` responses,
      correcting field names / the `*_liste` envelope keys / the `STDate` format (ISO vs the
      legacy `/Date(...)/` form) in the `ST*DTO`s + mapping + `decode*` seams +
      `StortingServiceTests` as needed, then wire `StortingService` into a minimal members +
      bill feed UI mirroring the Sweden set. Storting-only (unicameral), so no house picker.
      - (done) Wire `StortingService` into the minimal members + bill feed UI using the shared
        `LegislatureMembersView` / `LegislatureBillsFeedView` / `LegislatureListStore`
        generics + per-country config literals (see
        `docs/InternationalLegislatureSharedComponents.md`), mirroring the Sweden set:
        `NorwayMembersView`/`NorwayMemberDetailView` + `NorwayBillsFeedView`/`NorwayBillDetailView`
        (+ `NorwayMembersDestination`/`NorwayBillsDestination`). Not reachable from the
        `OtherLegislaturesView` hub yet.
      - (done) Live-verify the Storting response shapes against real responses, correcting the
        `ST*DTO`s + mapping + `decode*` seams + `StortingServiceTests` as needed. Flip the
        parent to `- [x]` when done.
    - (done) Bundle a simplified Norwegian electoral-district (valgdistrikt) or county (fylke)
      boundary GeoJSON under `EagleEye/Resources/` + a `NorwayCountyBoundary` model/loader
      mirroring `SwedenConstituencyBoundary.swift` / its loader (bundle → Douglas-Peucker
      simplify → disk cache; source from Kartverket / SSB published geometry). Context layer,
      not single-member districts (see the model-fit note on the parent). Add
      `EagleEyeTests/NorwayCountyBoundaryLoaderTests.swift`.
    - (done) Render the bundled boundaries on the map and wire a world-zoom tap on a district to
      a minimal `NorwayCountyDetailSheet` (name + a short note that Storting members are
      elected by multi-member PR), mirroring the Sweden county overlay/tap work via the
      shared `SubdivisionBoundary` / `SubdivisionLayerKind` machinery (a
      `.norwayCountyOutline` overlay role, `MapDataStore.subdivisionLoaders` entry,
      `DistrictMapView` subdivision-layer entry with the tap/detail-sheet callback).
    - (done) Add a "Norway" block to the `OtherLegislaturesView` hub (a `SectionSubheader` + two
      `PoliticaPlusGate`-wrapped `NavigationLink`s pushing `NorwayMembersDestination` /
      `NorwayBillsDestination`, plus the two `.navigationDestination` modifiers), mirroring
      how the UK / Canada / Ireland / Australia / Germany / Brazil / Netherlands / Sweden
      blocks are wired there. Update the "International legislatures" Feature Summary bullet +
      `docs/InternationalExpansion.md`'s status line + the "Next steps" list, then run the
      full `xcodebuild test -scheme EagleEye`, and flip the parent to `- [x]`.
  - (done) Next country: France — the doc's #9 pick (the entry after "Sweden / Norway" #8).
    Data: the Assemblée nationale open-data dumps (`data.assemblee-nationale.fr` — bulk
    JSON/XML of députés, dossiers législatifs, scrutins/votes) plus the cleaner
    `nosdeputes.fr` REST wrapper (Regards Citoyens) for députés + votes; the Sénat is a
    deferred upper chamber (bicameral, like Brazil / the Netherlands). French-language
    market, so an `fr` String Catalog i18n pass is one of the subtasks, mirroring the
    completed `de` / `pt-BR` / `nl` / `sv` / `nb` passes. MODEL-FIT NOTE: unlike Sweden /
    Norway / the Netherlands / Brazil, France elects its 577 Assemblée nationale députés
    from single-member constituencies (circonscriptions législatives) by two-round
    majority vote — so (like the UK / Canada / Ireland / Australia / Germany) the map
    subtask draws circonscriptions as real single-member districts and a world-zoom tap
    resolves the sitting député, via the shared `SubdivisionBoundary` /
    `SubdivisionLayerKind` machinery. Mirrors the completed Norway build one section up.
    - (done) Scaffold an `AssembleeNationaleService` + models (`FranceMember` députés,
      `FranceBill` dossiers législatifs, `FranceVote` scrutins) hitting the `nosdeputes.fr`
      REST wrapper (`/deputes/enmandat/json` for sitting députés, `/{slug}/json` for one
      député, `/dossiers/json` + `/dossier/{slug}/json` for legislative dossiers,
      `/votes/json` + `/scrutin/{numero}/json` for scrutins), mirroring `StortingService` /
      `RiksdagService`. Formal abstention exists in France (`pour` / `contre` / `abstention`
      / `nonvotant`), unlike Norway. No UI wiring.
    - (done) `fr` (French) i18n pass: add an `fr` String Catalog translation of the app's own
      UI chrome (labels / onboarding / section headers), mirroring the completed `de` /
      `pt-BR` / `nl` / `sv` / `nb` passes. Add `fr` to `knownRegions` in `project.pbxproj`
      and an `fr` `stringUnit` to every key in `EagleEye/Localizable.xcstrings` +
      `EagleEye/InfoPlist.xcstrings` that already carries `es`/`de`/`pt-BR`/`nl`/`sv`/`nb`,
      following those conventions (informal address, `proposition de loi` / `projet de loi`
      for legislative "bill", `code postal` for ZIP, proper-noun provider/licence strings
      left verbatim). May need human input on wording nuance.
    - (done) Live-verify the `nosdeputes.fr` `/deputes/enmandat/json`, `/{slug}/json`,
      `/dossiers/json`, `/votes/json`, and `/scrutin/{numero}/json` response shapes against
      real responses, correcting field names / envelope keys / date formats in the
      `AN*DTO`s + mapping + `decode*` seams + `AssembleeNationaleServiceTests` as needed,
      then wire `AssembleeNationaleService` into a minimal members + bill feed UI using the
      shared `LegislatureMembersView` / `LegislatureBillsFeedView` / `LegislatureListStore`
      generics + per-country config literals (see
      `docs/InternationalLegislatureSharedComponents.md`), mirroring the Norway set:
      `FranceMembersView`/`FranceMemberDetailView` + `FranceBillsFeedView`/`FranceBillDetailView`
      (+ `FranceMembersDestination`/`FranceBillsDestination`). Assemblée-only (Sénat
      deferred), so no house picker. Not reachable from the `OtherLegislaturesView` hub yet.
      - (done) Re-create the `AssembleeNationaleService` (`EagleEye/Services/France/`) +
        `FranceMember` / `FranceBill` / `FranceVote` models + `decode*` seams +
        `AssembleeNationaleServiceTests`, mirroring `StortingService` / `NorwayMember` /
        `NorwayBill` / `NorwayVote` — tolerant `AN*DTO`s (every field optional, flexible
        `*` list / per-element `{ "depute": … }` envelope decoding), an `ANDate` lenient
        parser, and a `FranceVotePosition` (`pour` / `contre` / `abstention` / `nonvotant`).
        The earlier scaffold subtask was lost from `git stash` (empty stash entry). No UI.
      - (done) Live-verify the five `nosdeputes.fr` response shapes against real responses,
        correcting the `AN*DTO`s + envelope keys + date formats + mapping + `decode*` seams
        + `AssembleeNationaleServiceTests` as needed. Found the roster/dossiers/scrutins
        endpoints materially differ from the scaffold's guesses (dossiers/scrutins need a
        `/{legislature}/…` path prefix, wrap under `sections`/`section` and
        `scrutins`/`scrutin` not `dossiers`/`dossier` and `votes`/`vote`, and the member
        detail's nested `groupe` object is `{organisme, fonction, debut_fonction}` not
        `{nom, acronyme}`); corrected all of it and added `AssembleeNationaleServiceTests`
        (didn't exist despite the parent subtask's checkbox). `/deputes/enmandat/json`
        (current roster) is live-empty — nosdeputes.fr hasn't ingested the 17th
        législature yet — and the individual `/16/scrutin/{numero}/json` detail endpoint
        returned HTTP 500 for every numero tried, so its per-deputy `votes` bucket shape
        remains an unverified best guess; both are documented in the service file's header.
      - (done) Wire `AssembleeNationaleService` into the minimal members + bill feed UI via the
        shared `LegislatureMembersView` / `LegislatureBillsFeedView` / `LegislatureListStore`
        generics + per-country config literals: `FranceMembersView`/`FranceMemberDetailView`
        + `FranceBillsFeedView`/`FranceBillDetailView` (+ `FranceMembersDestination` /
        `FranceBillsDestination`). Not reachable from the hub yet. Flip the parent to `- [x]`.
    - (done) Bundle a simplified French circonscription législative (single-member) boundary
      GeoJSON under `EagleEye/Resources/` + a `FranceConstituencyBoundary` model/loader
      mirroring `SwedenConstituencyBoundary.swift` / `NorwayCountyBoundary.swift` / its
      loader (bundle → Douglas-Peucker simplify → disk cache; source from data.gouv.fr /
      IGN published geometry). Real single-member districts (see the model-fit note on the
      parent). Add `EagleEyeTests/FranceConstituencyBoundaryLoaderTests.swift`.
    - (done) Render the bundled boundaries on the map and wire a world-zoom tap on a
      circonscription to resolve the sitting député (a minimal `FranceConstituencyDetailSheet`
      / member lookup), mirroring the UK / Canada / Ireland single-member overlay/tap work
      via the shared `SubdivisionBoundary` / `SubdivisionLayerKind` machinery (a
      `.franceConstituencyOutline` overlay role, `MapDataStore.subdivisionLoaders` entry,
      `DistrictMapView` subdivision-layer entry with the tap/detail-sheet callback).
    - (done) Add a "France" block to the `OtherLegislaturesView` hub (a `SectionSubheader` +
      two `PoliticaPlusGate`-wrapped `NavigationLink`s pushing `FranceMembersDestination` /
      `FranceBillsDestination`, plus the two `.navigationDestination` modifiers), mirroring
      how the UK / Canada / Ireland / Australia / Germany / Brazil / Netherlands / Sweden /
      Norway blocks are wired there. Update the "International legislatures" Feature Summary
      bullet + `docs/InternationalExpansion.md`'s status line + the "Next steps" list, then
      run the full `xcodebuild test -scheme EagleEye`, and flip the parent to `- [x]`.

- (done) Canada shipped without French. Add `fr-CA` to `knownRegions` and to both String
  Catalogs (`docs/InternationalExpansion.md` scores Canada "bilingual EN/FR"), or fold it
  into the in-flight France `fr` pass if that lands first.
  - (done) Back-fill the 118 untranslated `fr` keys in `EagleEye/Localizable.xcstrings` so `fr`
    reaches the de/es/nb/nl/pt-BR/sv 401-key coverage baseline (commit e126fbb back-filled
    those six languages but skipped `fr`).
  - (done) Add `fr-CA` to `knownRegions` in `project.pbxproj` and an `fr-CA` `stringUnit`
    mirroring `fr` for every key in `EagleEye/Localizable.xcstrings` +
    `EagleEye/InfoPlist.xcstrings` that carries `fr`, with Canadian-French usage adjustments
    (e.g. « courriel »). Flip the parent to `- [x]`.

#### Polish & tech debt

- (was open) Collapse the 10 near-verbatim `*MemberDetailView` files (`UK` / `Canada` / `Ireland` /
  `Australia` / `Germany` / `Brazil` / `Netherlands` / `Sweden` / `Norway` / `France`, plus
  `NetherlandsMemberDetailView`) into one shared `LegislatureMemberDetailView` generic driven
  by a per-country config: header (name / initials / `roleDescription` / `partyColor`), an
  ordered `[LegislatureInfoRow]` of `(title, systemImage, value?)`, an optional
  `publicProfileURL`, and the `MemberShareLink` metadata. The `infoSection` /
  `officialProfileSection` helpers and the private `String.nonEmptyValue` extension are
  copy-pasted identically across every file today (diff `SwedenMemberDetailView` vs
  `NorwayMemberDetailView` — only field names differ). Keep tiny per-country adapters that
  build the row list; delete the bodies. Reference
  `docs/InternationalLegislatureSharedComponents.md`.
- (was open) Same for the 10 near-verbatim `*BillDetailView` files: a shared
  `LegislatureBillDetailView` generic carrying the identical `shown`-vs-`row`
  detail-refetch-on-`.task` pattern (via `LegislatureListStore.detail` / a `billDetail`
  fetch closure) and an ordered info-row list, parameterized per country. Each file today
  re-implements the same `ScrollView` + `infoRow` scaffold and `.task` refetch with only
  field-name and `service` differences (diff `SwedenBillDetailView` vs `NorwayBillDetailView`).

#### Standing (never checked off)

- (was open) Review the whole project for improvement opportunities and new feature ideas. This task is a permanent fixture at the bottom of the list, not a one-and-done item — it will only ever be reached once every other task above it is checked off or blocked, i.e. it's filler for otherwise-idle runs. Each time you pick it: look at the project from a fresh angle (code quality/tech debt, UX polish, missing features vs. competitors, accessibility, performance, monetization, localization gaps, App Store positioning — vary the angle across picks), then add 1-3 new concrete, actionable "- [ ]" tasks to the appropriate section(s) above based on what you find. After adding those, leave THIS line exactly as "- [ ]" — do NOT check it off — so it remains available to be picked again the next time the rest of the list is exhausted.
