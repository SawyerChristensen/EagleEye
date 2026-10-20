# API key audit — the `apiKeyPlaceholder` services

Inventory half of the "Audit the data sources themselves" task in `TO DO.md`
(§ Data accuracy & test coverage). For every service that gates a live feed on a
configured API key, this records: which key it needs, whether that key is
configured in the checked-in `Secrets.plist`, and exactly what the user sees when
the key is absent — plus whether that surface currently *distinguishes*
not-configured / request-failed / genuinely-empty, which is the code half of the
task (tracked as the remaining subtasks under the same parent).

Last audited: 2026-10-19.

## Key configuration status

`Secrets.plist` (gitignored, checked into the working tree here) currently holds:

| Key | In `Secrets.plist` | In `Secrets.example.plist` | Real value configured |
|---|---|---|---|
| `CongressGovAPIKey` | yes (pool of 4) | yes | **yes** |
| `OpenFECAPIKey` | yes (1) | yes | **yes** |
| `CensusAPIKey` | yes (pool of 4) | yes | **yes** |
| `LegiScanAPIKey` | **no** | yes | **no** |
| `BundestagDIPAPIKey` | **no** | yes | **no** |
| `TheyVoteForYouAPIKey` | **no** | **no** | **no** |
| `GoogleCivicAPIKey` | **no** | yes | **no** |

So four keys are unconfigured and every surface below that depends on one of
them is dark. `TheyVoteForYouAPIKey` is not even named in the example plist, so a
fresh clone has no way to learn Australia needs it — see the blocked TODO line
"Configure the other two missing API keys".

## The `apiKeyPlaceholder` pattern

Each of these services declares `static let apiKeyPlaceholder = "YOUR_…"` and a
`static var configuredAPIKey` that resolves, in order: an environment variable →
a per-install-assigned key drawn from the `Secrets.plist` pool (via `APIKeyPool`)
→ the placeholder. A call then does
`guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else { throw .missingAPIKey }`
(or, for the non-throwing services, `guard isConfigured else { return nil/[] }`).

`CensusAPIKey` (an `enum` helper, not a `struct` service) is the same shape with
`placeholder` / `configured` / `isConfigured` and is included below because the
sibling `GovernorDetailView` fix lumped the Census ACS sections in with it.

## Surfaces, by key

### `CongressGovAPIKey` — Congress.gov (configured ✅)

| Surface | Service | Not-configured behavior | Distinguishes 3 states? |
|---|---|---|---|
| Federal representative roster | `CongressService` (+`Members`) via `RepresentativesStore` | Falls back to bundled sample delegation; `statusMessage` = "Showing sample data — add a Congress.gov API key to load live representatives." Request failure → "Representatives are temporarily unavailable." | **Yes** — model surface (`catch .missingAPIKey` vs `catch`), plus sample fallback |
| Federal bill feed | `CongressService` (+`Bills`) via `BillsStore` | Falls back to bundled sample bills; `statusMessage` = "Showing sample data — add a Congress.gov API key to load live bills." Request failure → "Couldn't load bills just now" / "showing saved bills". | **Yes** — model surface |
| Member DC office / phone / website | `MemberContactService.officeInfo` | **Fixed** (silent-`nil` subtask): `officeInfo` now `throws ServiceError.missingAPIKey` vs `.requestFailed` instead of a blanket `return nil`. `RepresentativeDetailView` fetches it on demand, holds a `contactLoadFailure`, and the contact section renders "Contact details aren't available in this build." / "Couldn't load contact details…" instead of just disappearing. `RepresentativesStore`'s eager path still folds a `nil` in silently (roster carries its own status line). | **Yes** — profile surface (`catch .missingAPIKey` vs `catch`) |
| Widget "top bill" | `EagleEyeWidget/TopBillWidget` | Widget stuck on "No bill available" (widget bundle has its own `Secrets.plist`; see the comment there). | **No** — one terminal string |

### `LegiScanAPIKey` — LegiScan (NOT configured ❌ — dark)

| Surface | Service | Not-configured behavior | Distinguishes 3 states? |
|---|---|---|---|
| Governor → "Laws Passed" | `LegiScanService.signedLaws` via `GovernorDetailView.loadLaws` | **Fixed** (completed TODO): `catch .missingAPIKey` vs other throw; empty state now says not-configured / request-failed / genuinely-empty separately, stale cache still shows through. | **Yes** — the reference fix for this task |
| State bill feed | `LegiScanService.masterList` via `StateBillsStore` | `catch { bills = []; statusMessage = error.localizedDescription }` → raw "No LegiScan API key configured." shown in `StateBillsFeedView`'s status slot, framed the same as any other failure. Genuinely-empty (no bills, no throw) shows no message. | **No** — raw `errorDescription`, no not-configured vs failed vs empty split |
| State legislator roster | `StateLegislatorService.legislators` via `StateLegislatorsStore` | Same as above: `catch { … statusMessage = error.localizedDescription }` → raw "No LegiScan API key configured." `noSessionFound` ("LegiScan has no legislative session on file for this state.") is a distinct throw but is surfaced the same undifferentiated way. | **No** — raw `errorDescription` |

### `BundestagDIPAPIKey` — Bundestag DIP (NOT configured ❌ — dark)

| Surface | Service | Not-configured behavior | Distinguishes 3 states? |
|---|---|---|---|
| Germany member roster | `BundestagParliamentService.currentMembers` via `LegislatureListStore` | **Fixed** (completed TODO): `ServiceError` conforms to `LegislatureLoadDiagnosable`, so `LegislatureListStore.load` classifies the throw into `loadFailure = .notConfigured`; `LegislatureMembersView` now heads the empty state "Live data needs an API key" + "This legislature's roster isn't available in this build." and drops the "Try Again" button. | **Yes** |
| Germany bill feed | `BundestagParliamentService.recentBills` via `LegislatureListStore` | Same via `LegislatureBillsFeedView` ("This legislature's bill feed isn't available in this build.", no retry). | **Yes** |

### `TheyVoteForYouAPIKey` — TheyVoteForYou (NOT configured ❌ — dark, not in example plist)

| Surface | Service | Not-configured behavior | Distinguishes 3 states? |
|---|---|---|---|
| Australia member roster | `AustraliaParliamentService.currentMembers` via `LegislatureListStore` | **Fixed** (completed TODO): same `LegislatureLoadDiagnosable` path as Germany → `loadFailure = .notConfigured`, "Live data needs an API key" empty state, no "Try Again". | **Yes** |
| Australia bill feed | `AustraliaParliamentService` (`.billsSourceUnavailable`, a *permanent* no-source condition, not a key problem) via `LegislatureListStore` | **Fixed**: `.billsSourceUnavailable` maps to `isSourcePermanentlyUnavailable` → `loadFailure = .sourceUnavailable`, its own "No bill feed available" / "No machine-readable source of bills exists for this legislature." copy, no "Try Again". | **Yes** — genuinely-absent, worded as such |

### `GoogleCivicAPIKey` — Google Civic Information (NOT configured ❌ — dark)

| Surface | Service | Not-configured behavior | Distinguishes 3 states? |
|---|---|---|---|
| Home briefing → "Voting near you" | `VotingLocationService` via `VotingLocationStore.refreshIfNeeded` | `nearest` throws `.notConfigured` before any request; the store returns `nil`, `votingFeed` stays `nil`, and `HomeBriefingView.votingCard` is `nil`, so the card is simply absent. | **No** — and deliberately so: the card only exists inside an election window anyway, so an "add an API key" placeholder would be dead copy for most of the cycle. The trade is that a *failed request* and a *missing key* look identical from the feed. |

### `OpenFECAPIKey` — OpenFEC (configured ✅)

| Surface | Service | Not-configured behavior | Distinguishes 3 states? |
|---|---|---|---|
| Profile → "Top Funders" (PAC + individual) | `OpenFECService` via `RepresentativeDetailView` | **Fixed** (silent-`nil` subtask): `RepresentativeDetailView` exposes `isFinanceConfigured`, and the Money tab's `pacFundersSection` / `individualFundersSection` now render "Add an OpenFEC API key to load top PAC/individual funders." when the key is absent, keeping "Funding data unavailable." / "Individual contributor data unavailable." for a failed request or a member who genuinely took no such money. Both new strings added across de/es/nl/pt-BR/nb/sv. | **Yes** — profile surface (`isConfigured` note vs the existing unavailable copy) |

### `CensusAPIKey` — Census ACS (configured ✅)

| Surface | Service | Not-configured behavior | Distinguishes 3 states? |
|---|---|---|---|
| District/state map sheet → population | `DistrictPopulationService` / `StatePopulationService` | **Fixed** (silent-`nil` subtask): the service throws `ServiceError.missingAPIKey` instead of `return nil`; the directory catches it into `isNotConfigured`, and `StateDetailSheet` renders "Population data isn't available in this build." in place of the population line. Request failure still leaves the cache untouched and retries. | **Yes** |
| District/state map sheet → top industries | `DistrictIndustryService` / `StateIndustryService` | **Fixed**: same pattern → `isNotConfigured`; `DistrictDetailSheet` / `StateDetailSheet` render "Industry data isn't available in this build." in place of the (otherwise perpetual) "Loading industries…" spinner / omitted section. | **Yes** |
| District map sheet → demographics | `DistrictDemographicsService` | **Fixed**: same pattern → `isNotConfigured`; `DistrictDetailSheet` renders "Demographic data isn't available in this build." in place of the spinner. Three new strings added across de/es/nl/pt-BR/nb/sv. | **Yes** |

## Reconciliation with the TODO's "11 services"

Counting distinct service *files* carrying `apiKeyPlaceholder` gives 10
(`CongressService` + its `+Members` / `+Bills` extensions counted once,
`MemberContactService`, `LegiScanService`, `StateLegislatorService`,
`AustraliaParliamentService`, `BundestagParliamentService`, `OpenFECService`,
`TopBillWidget`). Counting user-visible *surfaces* gives ~15 (the table rows
above). Adding the five `CensusAPIKey` ACS lookups — the parallel helper the
`GovernorDetailView` task treated as in-scope — lands near the "11" figure
depending on how `CongressService`'s two surfaces and the widget are grouped. The
exact number is not load-bearing; the tables above are the authoritative list.

## What the code half must still do

The federal Congress surfaces and `GovernorDetailView` already model the target:
`catch ServiceError.missingAPIKey` separately from any other `catch`, and let a
genuinely-empty result (successful fetch, zero rows) render its own copy. The
surfaces marked **No** above still need that split. Grouped into the remaining
subtasks under this task's parent line:

1. **LegiScan** — *done.* `StateBillsStore` + `StateLegislatorsStore` (and their
   views' empty/error slots) distinguish not-configured / request-failed /
   genuinely-empty, mirroring `GovernorDetailView`. New strings across all six
   catalog languages (`de` / `es` / `nl` / `pt-BR` / `nb` / `sv`).
2. **Germany + Australia** — *done.* `LegislatureLoadDiagnosable` (in
   `LegislatureListStore.swift`) lets a country `ServiceError` report
   `isMissingAPIKey` / `isSourcePermanentlyUnavailable`; `load` classifies the
   throw into a typed `LegislatureListStore.LoadFailure`
   (`.notConfigured` / `.sourceUnavailable` / `.requestFailed`), and the shared
   `LegislatureMembersView` / `LegislatureBillsFeedView` empty states word each
   case and hide "Try Again" where it can't help. Five new strings across all six
   catalog languages (`de` / `es` / `nl` / `pt-BR` / `nb` / `sv`).
3. **Silent-`nil` surfaces** — *done.* `MemberContactService`, `OpenFECService`
   funders, and the five `CensusAPIKey` ACS sections all now separate
   not-configured from request-failed: each service throws
   `ServiceError.missingAPIKey` (rather than returning `nil` / `[]`), the
   caller catches it into a typed flag, and the surface renders an explicit
   "…isn't available in this build." note where the section would be. Strings
   across all six catalog languages.
