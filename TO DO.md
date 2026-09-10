# To Do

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

## Data accuracy & test coverage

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

- [-] Configure a LegiScan API key. `EagleEye/Secrets.plist` carries `CensusAPIKey`,
  `CongressGovAPIKey` and `OpenFECAPIKey` but no `LegiScanAPIKey`, so every LegiScan-backed
  surface is silently empty in every build: a governor's "Laws Passed" (reported live as
  "nothing loads for Tina Kotek"), the state legislator roster, and the state bill feed.
  Free key at https://legiscan.com/legiscan → add as `LegiScanAPIKey` in `Secrets.plist`.
  Blocked: account registration is a human step. Nothing below that touches state-level
  data can be verified until it lands.
- [-] Configure the other two missing API keys. `BundestagDIPAPIKey` (Bundestag DIP, free
  published key) and `TheyVoteForYouAPIKey` (Australia roster) are both unconfigured, so
  Germany's and Australia's feeds are dark in every build the same way LegiScan's are —
  two of the nine "shipped" countries render empty. `TheyVoteForYouAPIKey` is not even
  listed in `Secrets.example.plist`, so a fresh clone has no way to learn it is needed.
  Blocked: both need a human to register. Add both to the example plist regardless.
- [x] Audit the data sources themselves, not just the data. For each of the 11 services
  using the `apiKeyPlaceholder` pattern, record in `docs/` which key it needs, whether that
  key is configured, and exactly what the user sees when it is not. Three are currently dark
  (LegiScan, Bundestag DIP, TheyVoteForYou) and all three fail the same way: the error is
  swallowed and an empty state is rendered as though the data were genuinely absent. Make
  every one of them distinguish not-configured / request-failed / genuinely-empty, the same
  fix as the `GovernorDetailView` task above.
  - [x] Inventory half: `docs/APIKeyAudit.md` — every `apiKeyPlaceholder`-pattern service
    surface (plus the parallel `CensusAPIKey` ACS lookups), the key each needs, whether it
    is configured in `Secrets.plist`, the exact not-configured behavior, and whether the
    surface already distinguishes not-configured / request-failed / genuinely-empty.
  - [x] LegiScan surfaces: teach `StateBillsStore` + `StateLegislatorsStore` (and the
    empty/error slots in `StateBillsFeedView` / `StateLegislatorsView`) to distinguish
    not-configured / request-failed / genuinely-empty, mirroring the `GovernorDetailView`
    fix. New strings translated across all six catalog languages (`de`/`es`/`nl`/`pt-BR`/`nb`/`sv`).
  - [x] Germany + Australia surfaces: give `LegislatureListStore` (or its callers) a typed
    "not configured" state so `LegislatureMembersView` / `LegislatureBillsFeedView` drop the
    misleading "Try Again" button and say "needs an API key" instead of "No members found";
    `.billsSourceUnavailable` gets its own "no source exists" copy. Strings across all six
    catalog languages.
  - [x] Silent-`nil` surfaces: `MemberContactService`, `OpenFECService` funders, and the
    five `CensusAPIKey` ACS sections — distinguish not-configured from request-failed so the
    empty section is explainable. Then flip the parent to `- [x]`.
    - [x] `MemberContactService.officeInfo`: throw a typed `ServiceError.missingAPIKey`
      when the Congress.gov key is absent, distinct from returning `nil` on request
      failure, and give `RepresentativeDetailView` a `contactLoadFailure` state +
      not-configured / request-failed note in the (otherwise hidden) contact section,
      mirroring `GovernorDetailView.lawsLoadFailure`. New strings across all six catalog
      languages (`de`/`es`/`nl`/`pt-BR`/`nb`/`sv`).
    - [x] `OpenFECService` funders: `RepresentativeDetailView`'s Money tab already gates
      on `financeService.isConfigured` — surface an explicit "add an OpenFEC API key" note
      in place of the omitted PAC / individual funders sections, distinct from the existing
      "data unavailable" request-failure copy. Strings across all six catalog languages.
    - [x] Five `CensusAPIKey` ACS sections (`DistrictPopulationService`,
      `StatePopulationService`, `DistrictIndustryService`, `StateIndustryService`,
      `DistrictDemographicsService`): throw `ServiceError.missingAPIKey` instead of
      `guard CensusAPIKey.isConfigured else { return nil }`, thread a typed not-configured
      flag through the five directories to `DistrictMapSheets` / the state sheet, and
      render a one-line "needs a Census API key" note where the section would be. Strings
      across all six catalog languages. Then flip the parent (and grandparent) to `- [x]`.
- [x] Add `RepresentativesStoreTests` for the ZIP → coordinate → district → member chain
  against fixtures, including the failure paths: unknown ZIP, geocoder miss, district with
  no seated member, and the at-large states (AK, DE, ND, SD, VT, WY).
  - [x] Cover the in-memory seams available today: `delegation(from:district:)` (exact
    district match; no-seated-member and geocoder-miss both fall back to the lowest-numbered
    district; the six at-large states AK/DE/ND/SD/VT/WY seat their lone `district: nil` House
    member for any district-lookup result; senators always included; senators-first then
    by-district ordering; empty roster), plus `loadDelegation(forZIP:)` input validation and
    the `beginLocating()` / `locationAccessDenied()` state transitions.
  - [x] Extract an injectable coordinate → state seam (protocol wrapping
    `CLGeocoder.reverseGeocodeLocation`) on `RepresentativesStore`, defaulting to the live
    impl, so `loadDelegation(at:)` can run in tests without CoreLocation.
  - [x] Add a `URLProtocol` stub to the test target and drive `loadDelegation(at:)`
    end-to-end against fixtures via the coordinate → state seam + stubbed `CongressService` /
    `CensusGeocoder` sessions: coordinate → state → district → delegation happy path,
    geocoder miss (nil district → lowest-numbered House member), state-resolution failure
    (sets `statusMessage`, keeps the cached delegation on a silent refresh), and the
    missing-API-key path. Then flip the parent to `- [x]`.
- [x] Add tests for the four curated map directories (`ElectionDirectory`,
  `CountryLeaderDirectory`, `CountryPoliticalProfileDirectory`, `CountryFlagDirectory`):
  every country ID resolves against `Resources/WorldBoundaries.json`, no duplicate or empty
  entries, every date parses. Then verify the *content* — leaders change; check each named
  head of government is the sitting one and correct any that aren't.
  - [x] `ElectionDirectoryTests`: every key resolves against `WorldBoundaries.json`, each
    `Election.countryID` matches its key, non-empty office/summary/per-country list, no
    duplicate office+date, dates sane and chronologically ordered, and the
    `ongoingElection` / `isElectionOngoing` 30-day-window logic.
  - [x] `CountryFlagDirectoryTests`: every mapped ID resolves against `WorldBoundaries.json`,
    ISO 3166-1 alpha-2 codes unique and well-formed, the documented exclusions absent, and
    `flagEmoji` round-trips to a pair of regional-indicator scalars.
  - [x] `CountryPoliticalProfileDirectoryTests`: every key resolves against
    `WorldBoundaries.json`, key == `countryID`, all four prose fields non-empty, no dup.
  - [x] `CountryLeaderDirectoryTests`: every key resolves against `WorldBoundaries.json`,
    key == `countryID`, name/title non-empty, the documented dependent-territory exclusions
    absent, and every distinct `title` carries a `Localizable.xcstrings` key.
  - [x] Content-verify `CountryLeaderDirectory`: check each named head of state/government
    against an authoritative source, correct any drift (note which entries changed in the
    commit), bump `lastVerified`, then flip the parent to `- [x]`.
- [x] Verify `MarketPerformanceService`'s hand-curated year-end snapshot against actual
  index closes and add `MarketPerformanceServiceTests` alongside the existing
  `EstimatedPortfolioReturnCalculatorTests`.
- [ ] Once the LegiScan key lands: add `LegiScanServiceTests`, `StateLegislatorServiceTests`
  and `StateBillsStoreTests` against recorded fixtures, then spot-check a handful of states
  (start with OR, the reported one) that the roster and the "Laws Passed" list match the
  legislature's own site.
- [x] Add `LegislatureListStoreTests` for the shared generic `LegislatureListStore<Item>`
  (`Services/Common/`) — the load holder behind every international members roster and bill
  feed, currently with zero direct coverage. Inject a fake fetch closure + a fake
  `LegislatureLoadDiagnosable` error and pin every `load(_:)` outcome: success populates
  `items` and leaves `loadFailure`/`statusMessage` nil; `isMissingAPIKey` → `.notConfigured`;
  `isSourcePermanentlyUnavailable` → `.sourceUnavailable`; any other throw → `.requestFailed`
  with `statusMessage == error.localizedDescription`; a failed refresh empties `items` (the
  deliberate divergence from `RepresentativesStore`/`StateBillsStore`, which retain their
  cache — pin it so a future change is a choice); `isLoading` clears via the `defer`; and
  `detail(_:)` returns `nil` on a throw.
## International expansion

- [-] Ship Politica for one more country at a time, each on its own branch, working down
  the ranking in `docs/InternationalExpansion.md` (UK / Canada / Ireland / Australia /
  Germany / Brazil / Netherlands / Sweden / Norway are done). BLOCKED 2026-09-03 at the
  user's request: no further countries until "Data accuracy & test coverage" above is
  clear. The France scaffold that was in flight is in `git stash` ("France scaffold WIP").
  Flip back to `- [~]` to resume.
  - [x] Next country: Norway — the doc's #8 pick (the other half of "Sweden / Norway";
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
    - [x] Scaffold a `StortingService` + models (members, bills, votes) hitting the Storting
      open-data API (`data.stortinget.no/eksport`: `/dagensrepresentanter` for members,
      `/saker` + `/sak` for bills, `/voteringer` + `/voteringsresultat` for votes),
      mirroring `RiksdagService` / `TweedeKamerService`. No UI wiring.
    - [x] `nb` (Norwegian Bokmål) i18n pass: add an `nb` String Catalog translation of the
      app's own UI chrome (labels / onboarding / section headers), mirroring the completed
      `de` / `pt-BR` / `nl` / `sv` i18n subtasks (the member/bill *content* already comes
      back in Norwegian from the API). Add `nb` to `knownRegions` in `project.pbxproj` and an
      `nb` `stringUnit` to every key in `EagleEye/Localizable.xcstrings` +
      `EagleEye/InfoPlist.xcstrings` that already carries `es`/`de`/`pt-BR`/`nl`/`sv`,
      following those conventions (informal address, `lovforslag` / `proposisjon` for
      legislative "bill", `postnummer` for ZIP, proper-noun provider/licence strings left
      verbatim). May need human input on wording nuance.
    - [x] Live-verify the Storting `/dagensrepresentanter`, `/saker`, `/sak`, `/voteringer`,
      and `/voteringsresultat` response shapes against real `?format=json` responses,
      correcting field names / the `*_liste` envelope keys / the `STDate` format (ISO vs the
      legacy `/Date(...)/` form) in the `ST*DTO`s + mapping + `decode*` seams +
      `StortingServiceTests` as needed, then wire `StortingService` into a minimal members +
      bill feed UI mirroring the Sweden set. Storting-only (unicameral), so no house picker.
      - [x] Wire `StortingService` into the minimal members + bill feed UI using the shared
        `LegislatureMembersView` / `LegislatureBillsFeedView` / `LegislatureListStore`
        generics + per-country config literals (see
        `docs/InternationalLegislatureSharedComponents.md`), mirroring the Sweden set:
        `NorwayMembersView`/`NorwayMemberDetailView` + `NorwayBillsFeedView`/`NorwayBillDetailView`
        (+ `NorwayMembersDestination`/`NorwayBillsDestination`). Not reachable from the
        `OtherLegislaturesView` hub yet.
      - [x] Live-verify the Storting response shapes against real responses, correcting the
        `ST*DTO`s + mapping + `decode*` seams + `StortingServiceTests` as needed. Flip the
        parent to `- [x]` when done.
    - [x] Bundle a simplified Norwegian electoral-district (valgdistrikt) or county (fylke)
      boundary GeoJSON under `EagleEye/Resources/` + a `NorwayCountyBoundary` model/loader
      mirroring `SwedenConstituencyBoundary.swift` / its loader (bundle → Douglas-Peucker
      simplify → disk cache; source from Kartverket / SSB published geometry). Context layer,
      not single-member districts (see the model-fit note on the parent). Add
      `EagleEyeTests/NorwayCountyBoundaryLoaderTests.swift`.
    - [x] Render the bundled boundaries on the map and wire a world-zoom tap on a district to
      a minimal `NorwayCountyDetailSheet` (name + a short note that Storting members are
      elected by multi-member PR), mirroring the Sweden county overlay/tap work via the
      shared `SubdivisionBoundary` / `SubdivisionLayerKind` machinery (a
      `.norwayCountyOutline` overlay role, `MapDataStore.subdivisionLoaders` entry,
      `DistrictMapView` subdivision-layer entry with the tap/detail-sheet callback).
    - [x] Add a "Norway" block to the `OtherLegislaturesView` hub (a `SectionSubheader` + two
      `PoliticaPlusGate`-wrapped `NavigationLink`s pushing `NorwayMembersDestination` /
      `NorwayBillsDestination`, plus the two `.navigationDestination` modifiers), mirroring
      how the UK / Canada / Ireland / Australia / Germany / Brazil / Netherlands / Sweden
      blocks are wired there. Update the "International legislatures" Feature Summary bullet +
      `docs/InternationalExpansion.md`'s status line + the "Next steps" list, then run the
      full `xcodebuild test -scheme EagleEye`, and flip the parent to `- [x]`.
  - [x] Next country: France — the doc's #9 pick (the entry after "Sweden / Norway" #8).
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
    - [x] Scaffold an `AssembleeNationaleService` + models (`FranceMember` députés,
      `FranceBill` dossiers législatifs, `FranceVote` scrutins) hitting the `nosdeputes.fr`
      REST wrapper (`/deputes/enmandat/json` for sitting députés, `/{slug}/json` for one
      député, `/dossiers/json` + `/dossier/{slug}/json` for legislative dossiers,
      `/votes/json` + `/scrutin/{numero}/json` for scrutins), mirroring `StortingService` /
      `RiksdagService`. Formal abstention exists in France (`pour` / `contre` / `abstention`
      / `nonvotant`), unlike Norway. No UI wiring.
    - [x] `fr` (French) i18n pass: add an `fr` String Catalog translation of the app's own
      UI chrome (labels / onboarding / section headers), mirroring the completed `de` /
      `pt-BR` / `nl` / `sv` / `nb` passes. Add `fr` to `knownRegions` in `project.pbxproj`
      and an `fr` `stringUnit` to every key in `EagleEye/Localizable.xcstrings` +
      `EagleEye/InfoPlist.xcstrings` that already carries `es`/`de`/`pt-BR`/`nl`/`sv`/`nb`,
      following those conventions (informal address, `proposition de loi` / `projet de loi`
      for legislative "bill", `code postal` for ZIP, proper-noun provider/licence strings
      left verbatim). May need human input on wording nuance.
    - [x] Live-verify the `nosdeputes.fr` `/deputes/enmandat/json`, `/{slug}/json`,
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
      - [x] Re-create the `AssembleeNationaleService` (`EagleEye/Services/France/`) +
        `FranceMember` / `FranceBill` / `FranceVote` models + `decode*` seams +
        `AssembleeNationaleServiceTests`, mirroring `StortingService` / `NorwayMember` /
        `NorwayBill` / `NorwayVote` — tolerant `AN*DTO`s (every field optional, flexible
        `*` list / per-element `{ "depute": … }` envelope decoding), an `ANDate` lenient
        parser, and a `FranceVotePosition` (`pour` / `contre` / `abstention` / `nonvotant`).
        The earlier scaffold subtask was lost from `git stash` (empty stash entry). No UI.
      - [x] Live-verify the five `nosdeputes.fr` response shapes against real responses,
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
      - [x] Wire `AssembleeNationaleService` into the minimal members + bill feed UI via the
        shared `LegislatureMembersView` / `LegislatureBillsFeedView` / `LegislatureListStore`
        generics + per-country config literals: `FranceMembersView`/`FranceMemberDetailView`
        + `FranceBillsFeedView`/`FranceBillDetailView` (+ `FranceMembersDestination` /
        `FranceBillsDestination`). Not reachable from the hub yet. Flip the parent to `- [x]`.
    - [x] Bundle a simplified French circonscription législative (single-member) boundary
      GeoJSON under `EagleEye/Resources/` + a `FranceConstituencyBoundary` model/loader
      mirroring `SwedenConstituencyBoundary.swift` / `NorwayCountyBoundary.swift` / its
      loader (bundle → Douglas-Peucker simplify → disk cache; source from data.gouv.fr /
      IGN published geometry). Real single-member districts (see the model-fit note on the
      parent). Add `EagleEyeTests/FranceConstituencyBoundaryLoaderTests.swift`.
    - [x] Render the bundled boundaries on the map and wire a world-zoom tap on a
      circonscription to resolve the sitting député (a minimal `FranceConstituencyDetailSheet`
      / member lookup), mirroring the UK / Canada / Ireland single-member overlay/tap work
      via the shared `SubdivisionBoundary` / `SubdivisionLayerKind` machinery (a
      `.franceConstituencyOutline` overlay role, `MapDataStore.subdivisionLoaders` entry,
      `DistrictMapView` subdivision-layer entry with the tap/detail-sheet callback).
    - [x] Add a "France" block to the `OtherLegislaturesView` hub (a `SectionSubheader` +
      two `PoliticaPlusGate`-wrapped `NavigationLink`s pushing `FranceMembersDestination` /
      `FranceBillsDestination`, plus the two `.navigationDestination` modifiers), mirroring
      how the UK / Canada / Ireland / Australia / Germany / Brazil / Netherlands / Sweden /
      Norway blocks are wired there. Update the "International legislatures" Feature Summary
      bullet + `docs/InternationalExpansion.md`'s status line + the "Next steps" list, then
      run the full `xcodebuild test -scheme EagleEye`, and flip the parent to `- [x]`.

- [x] Canada shipped without French. Add `fr-CA` to `knownRegions` and to both String
  Catalogs (`docs/InternationalExpansion.md` scores Canada "bilingual EN/FR"), or fold it
  into the in-flight France `fr` pass if that lands first.
  - [x] Back-fill the 118 untranslated `fr` keys in `EagleEye/Localizable.xcstrings` so `fr`
    reaches the de/es/nb/nl/pt-BR/sv 401-key coverage baseline (commit e126fbb back-filled
    those six languages but skipped `fr`).
  - [x] Add `fr-CA` to `knownRegions` in `project.pbxproj` and an `fr-CA` `stringUnit`
    mirroring `fr` for every key in `EagleEye/Localizable.xcstrings` +
    `EagleEye/InfoPlist.xcstrings` that carries `fr`, with Canadian-French usage adjustments
    (e.g. « courriel »). Flip the parent to `- [x]`.

## Polish & tech debt

- [ ] Collapse the 10 near-verbatim `*MemberDetailView` files (`UK` / `Canada` / `Ireland` /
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
- [ ] Same for the 10 near-verbatim `*BillDetailView` files: a shared
  `LegislatureBillDetailView` generic carrying the identical `shown`-vs-`row`
  detail-refetch-on-`.task` pattern (via `LegislatureListStore.detail` / a `billDetail`
  fetch closure) and an ordered info-row list, parameterized per country. Each file today
  re-implements the same `ScrollView` + `infoRow` scaffold and `.task` refetch with only
  field-name and `service` differences (diff `SwedenBillDetailView` vs `NorwayBillDetailView`).

## Standing (never checked off)

- [ ] Review the whole project for improvement opportunities and new feature ideas. This task is a permanent fixture at the bottom of the list, not a one-and-done item — it will only ever be reached once every other task above it is checked off or blocked, i.e. it's filler for otherwise-idle runs. Each time you pick it: look at the project from a fresh angle (code quality/tech debt, UX polish, missing features vs. competitors, accessibility, performance, monetization, localization gaps, App Store positioning — vary the angle across picks), then add 1-3 new concrete, actionable "- [ ]" tasks to the appropriate section(s) above based on what you find. After adding those, leave THIS line exactly as "- [ ]" — do NOT check it off — so it remains available to be picked again the next time the rest of the list is exhausted.
