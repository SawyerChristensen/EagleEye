# Collapsing the UK / Canada / Ireland store + view triplets

*Working doc for the "Collapse the three near-identical international members/bills
store + view sets into shared generic components" task in `TO DO.md`.*
*Written 2026-09-02 as analysis + plan. **Status (updated 2026-09-03): fully
implemented.** All five slices below landed — `LegislatureListStore<Item>`
(`Services/Common/`) replaced the six `*MembersStore`/`*BillsStore` copies,
`LegislatureBillsFeedView` + `LegislatureBillsFeedConfig` + `LegislatureBillBadge`
(`Views/Bills/`) and `LegislatureMembersView` + `LegislatureMembersConfig`
(`Views/Representatives/`) replaced the feed/roster bodies, and each
`UK/Canada/Ireland` `*MembersView`/`*BillsFeedView` is now a per-country config
literal + wrapper. The `partyColor`/`initials` extensions stayed on the member
views (still used by the `*MemberDetailView`s). `xcodebuild test -scheme EagleEye`
is green.*

The three international legislatures (UK, Canada, Ireland) each ship a parallel
set of four files that were written by copying the previous country's version and
swapping the type names. This doc diffs those files, separates what is genuinely
identical from what legitimately varies per country, and proposes the smallest
shared abstraction that removes the duplication without flattening the
per-country customization points. It closes with the recommended implementation
slices (each small enough for one run) for the follow-up subtasks.

## Files in scope

| Concern | UK | Canada | Ireland | Lines each |
|---|---|---|---|---|
| Members store | `Services/UK/UKMembersStore.swift` | `Services/Canada/CanadaMembersStore.swift` | `Services/Ireland/IrelandMembersStore.swift` | 44–45 |
| Bills store | `Services/UK/UKBillsStore.swift` | `Services/Canada/CanadaBillsStore.swift` | `Services/Ireland/IrelandBillsStore.swift` | 55–59 |
| Bills feed view | `Views/Bills/UKBillsFeedView.swift` | `Views/Bills/CanadaBillsFeedView.swift` | `Views/Bills/IrelandBillsFeedView.swift` | 158 |
| Members roster view | `Views/Representatives/UKMembersView.swift` | `Views/Representatives/CanadaMembersView.swift` | `Views/Representatives/IrelandMembersView.swift` | 152–166 |

Total ≈ **1 300 lines** across 12 files. The per-country *detail* views
(`UKMemberDetailView`, `UKBillDetailView`, …) and the *models* are **out of
scope** — they carry real per-country field differences and are not near-copies.

---

## 1. Members store — `*MembersStore.swift`

### Identical (all three)

- `@MainActor @Observable final class` holding `private(set) var members`,
  `private(set) var isLoading = false`, `private(set) var statusMessage: String?`.
- `private let service` + `init(service: … = …())`.
- `load` body verbatim: `isLoading = true` → `statusMessage = nil` →
  `defer { isLoading = false }` → `do { members = try await <call> } catch
  { members = []; statusMessage = error.localizedDescription }`.

### Varies

| Axis | UK | Canada | Ireland |
|---|---|---|---|
| Element type | `UKMember` | `CanadaMember` | `IrelandMember` |
| Service type | `UKParliamentService` | `CanadaParliamentService` | `OireachtasService` |
| `load` signature | `load(house: UKHouse)` | `load()` | `load(house: IrelandHouse)` |
| Service call | `currentMembers(house:)` | `currentMembers()` | `currentMembers(house:)` |
| Post-processing | `.sorted { name … }` | none | none |
| Doc-comment prose | per-source wording | " | " |

**Observation:** the only real variation is *"what async call produces the
array"*. The house parameter, the service, and the optional sort all live
entirely inside that one closure.

---

## 2. Bills store — `*BillsStore.swift`

### Identical (all three)

- Same observable shape as the members store, with `bills` instead of `members`.
- `load()` body verbatim (no parameter), calling `service.recentBills()`.
- `detail(for:) async -> Bill?` body verbatim: `do { return try await <call> }
  catch { return nil }`.

### Varies

| Axis | UK | Canada | Ireland |
|---|---|---|---|
| Element type | `UKBill` | `CanadaBill` | `IrelandBill` |
| Service type | `UKParliamentService` | `CanadaParliamentService` | `OireachtasService` |
| `detail` inner call | `billDetail(id: bill.parliamentID)` | `billDetail(number:parliament:session:)` | `billDetail(year:number:)` |

**Observation:** identical to the members store plus one extra method whose only
variation is, again, *"what async call produces the value"*.

---

## 3. Bills feed view — `*BillsFeedView.swift`

These are **byte-for-byte identical except for identifiers and five string/closure
sites**. 158 lines each.

### Identical (all three)

- `struct <C>BillsDestination: Hashable {}`.
- `@State private var store = <C>BillsStore()`.
- `body`: `Group` with the three-way branch — `ProgressView("Loading bills…")`
  when `bills.isEmpty && isLoading`; `errorCollectingBills` when `bills.isEmpty`;
  else `List(store.bills)` of `NavigationLink(value:)` → `<C>BillRow`, with
  `.alignmentGuide(.listRowSeparatorLeading) { _ in 0 }`, `.listStyle(.plain)`,
  `.refreshable { await store.load() }`.
- `.navigationBarTitleDisplayMode(.inline)`, `.navigationDestination(for:
  <C>Bill.self)`, `.task { await store.load() }`.
- `errorCollectingBills`: `VStack(spacing: 6)` — `Text("Error collecting bill
  information")` `.font(.title3.weight(.semibold))` `.isHeader`, plus the
  optional `statusMessage` text; `.padding(.horizontal, 32)`.
- `<C>BillRow`: `VStack(alignment: .leading, spacing: 6)` — `HStack` of
  `<C>BillStatusBadge` + `Spacer` + optional formatted date; `Text(bill.title)`
  `.font(.headline)`; a one-line origin-house caption `.subheadline`
  `.foregroundStyle(.secondary)` `.lineLimit(2)`; `.padding(.vertical, 4)`;
  `.accessibilityElement(children: .combine)`.
- `<C>BillStatusBadge`: `@Environment(\.colorScheme)`; the dark-mode `blue`
  helper (`Color(red: 0.40, green: 0.66, blue: 1.0)` vs `.blue`); `label` /
  `symbolName` / `foregroundColor` / `backgroundColor` computed the same way off
  one "is this bill finalised" boolean; `body` = `HStack(spacing: 6)` of a
  hidden `Image(systemName:)` + `Text`, `.font(.caption.weight(.semibold))`
  `.lineLimit(1)`, capsule background at 0.1 / 0.18 opacity.
- `#if DEBUG #Preview { NavigationStack { <C>BillsFeedView() } }`.

### Varies

| Axis | UK | Canada | Ireland |
|---|---|---|---|
| `navigationTitle` | "UK Parliament Bills" | "Parliament of Canada Bills" | "Oireachtas Bills" |
| Row date field | `bill.lastUpdated` | `bill.lastEvent` | `bill.lastUpdated` |
| Row origin caption | `"Started in the \(commons ? "House of Commons" : "House of Lords")"` | `"Introduced in the \(bill.originatingChamber.displayName)"` | `"Introduced in \(bill.originatingHouse.displayName)"` |
| Badge "finalised" flag | `bill.isAct` | `bill.receivedRoyalAssent` | `bill.isEnacted` |
| Badge final label | "Act of Parliament" | "Royal Assent" | "Enacted" |
| Badge in-progress label | `bill.currentStage ?? "In progress"` | `bill.status ?? "In progress"` | `bill.currentStage ?? bill.status ?? "In progress"` |
| Badge number prefix | *(none)* | `"\(bill.number) · "` | `"\(bill.number) · "` |

---

## 4. Members roster view — `*MembersView.swift`

152 lines (Canada, no picker) / 163 (UK) / 166 (Ireland).

### Identical (all three)

- `struct <C>MembersDestination: Hashable {}`.
- `@State private var store = <C>MembersStore()`.
- `body`: `Group` three-way branch — `ProgressView("Loading members…")`;
  `noMembersFound`; else `ScrollView { VStack(alignment: .leading, spacing: 0)
  { SectionSubheader(title:) ; ForEach(indices) { NavigationLink(value:) →
  <C>MemberRow ; if not last: RowDivider() } } }` with `.padding(.horizontal,
  20).padding(.vertical, 12)`.
- `.navigationBarTitleDisplayMode(.inline)`,
  `.navigationDestination(for: <C>Member.self)`.
- `noMembersFound`: same shape as `errorCollectingBills` but "No members found".
- `<C>MemberRow`: `HStack(spacing: 16)` — 64×64 `ZStack` of
  `Circle().fill(member.partyColor.gradient)` + `Text(member.initials)`
  `.font(.system(size: 28, weight: .semibold))` `.white`; `VStack` of
  `Text(member.name)` `.title3.weight(.semibold)` + `Text(member.constituency ??
  member.party)` `.subheadline.secondary`; `Spacer`; a `chevron.right`;
  `.padding(.vertical, 12)`; `.contentShape(Rectangle())`;
  `.accessibilityElement(children: .ignore)`
  `.accessibilityLabel("\(member.name), \(member.roleDescription)")`
  `.accessibilityAddTraits(.isButton)`.
- `extension <C>Member { var initials }` — identical implementation (first letter
  of up to two name components).
- `#if DEBUG #Preview`.

### Varies

| Axis | UK | Canada | Ireland |
|---|---|---|---|
| House picker | Commons/Lords segmented, `.safeAreaInset(edge: .top)` + `@State house` + `.task(id: house)` | *(none)*, plain `.task` | Dáil/Seanad segmented, same shape as UK |
| `SectionSubheader` title | `house.displayName` | `CanadaChamber.commons.displayName` | `house.displayName` |
| `navigationTitle` | "UK Parliament" | "Parliament of Canada" | "Oireachtas" |
| `partyColor` map | 7 UK parties | 5 federal parties | 8 Irish parties, diacritic-folded key |

---

## 5. Proposed shared abstraction

### 5.1 Stores → one generic "remote list" holder

Every store variation is *"which async call fills the array"*. So drop the
per-country service field and inject the fetch as a closure at call time.

```swift
// Services/Common/LegislatureListStore.swift
@MainActor
@Observable
final class LegislatureListStore<Element> {
    private(set) var items: [Element] = []
    private(set) var isLoading = false
    private(set) var statusMessage: String?

    /// Runs `fetch`, mirroring the old `*Store.load()` bodies: clears the error,
    /// shows the spinner, and on failure empties `items` and surfaces
    /// `error.localizedDescription`.
    func load(_ fetch: () async throws -> [Element]) async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }
        do { items = try await fetch() }
        catch { items = []; statusMessage = error.localizedDescription }
    }

    /// One-shot detail fetch that swallows errors (callers fall back to the row
    /// data they already hold). Mirrors the old `*BillsStore.detail(for:)`.
    func detail<T>(_ fetch: () async throws -> T?) async -> T? {
        (try? await fetch()) ?? nil
    }
}
```

- The members views use `LegislatureListStore<UKMember>` etc. and call
  `store.load { try await service.currentMembers(house: house) }` — the `house:`
  variation and the UK's `.sorted` both move into that one-line closure, held by
  the view alongside a `private let service = UKParliamentService()`.
- The bills views use `LegislatureListStore<UKBill>` and call
  `store.load { try await service.recentBills() }` and
  `store.detail { try await service.billDetail(id: bill.parliamentID) }`.
- Deletes all six `*Store.swift` files (~300 lines) for one ~35-line generic.

*Naming trade-off:* a single `LegislatureListStore` covers both members and
bills; a reader loses the `members` / `bills` property name. Mitigation: keep the
property `items` and let call sites read `store.items`, or add thin
`typealias LegislatureMembersStore<M> = LegislatureListStore<M>` if the older
names are worth preserving. Recommend the single type + `items`.

### 5.2 Bills feed → one generic view + a per-country config

```swift
// Views/Bills/LegislatureBillsFeedView.swift
struct LegislatureBillBadge {           // what the status capsule needs
    let isFinal: Bool                   // isAct / receivedRoyalAssent / isEnacted
    let finalLabel: String              // "Act of Parliament" / "Royal Assent" / "Enacted"
    let inProgressLabel: String         // currentStage ?? status ?? "In progress"
    var numberPrefix: String? = nil     // "C-30 · " for Canada/Ireland, nil for UK
}

struct LegislatureBillsFeedConfig<Bill: Identifiable & Hashable> {
    let navigationTitle: String
    let updatedDate: (Bill) -> Date?
    let originCaption: (Bill) -> String
    let badge: (Bill) -> LegislatureBillBadge
}

struct LegislatureBillsFeedView<Bill: Identifiable & Hashable, Detail: View>: View {
    let config: LegislatureBillsFeedConfig<Bill>
    let load: () async -> [Bill]
    @ViewBuilder let detail: (Bill) -> Detail
    // owns @State private var store = LegislatureListStore<Bill>()
    // renders the identical Group/List/errorCollectingBills/Row/Badge body,
    // driving the badge + row strings through `config`
}
```

Each `*BillsFeedView.swift` shrinks to: the `…BillsDestination` struct, a
`static` (or file-scope) `LegislatureBillsFeedConfig` literal, and a ~10-line
wrapper `View` that instantiates `LegislatureBillsFeedView` with that config, the
`{ try await UKParliamentService().recentBills() }` closure, and a
`{ UKBillDetailView(bill: $0) }` detail builder. ~30 lines per country vs 158.

### 5.3 Members roster → one generic view + a per-country config

```swift
struct LegislatureMembersConfig<Member: Identifiable & Hashable, House: Hashable> {
    let navigationTitle: String
    /// Empty ⇒ no picker (Canada). Otherwise the segmented options, in order.
    let houses: [(label: String, value: House)]
    let sectionTitle: (House?) -> String
    let partyColor: (Member) -> Color
    let initials: (Member) -> String
    let rowSubtitle: (Member) -> String        // constituency ?? party
    let rowAccessibilityLabel: (Member) -> String
}
```

`LegislatureMembersView<Member, House, Detail>` owns the `@State house: House?`
(seeded from `houses.first`), the `.safeAreaInset` picker shown only when
`!houses.isEmpty`, the `LegislatureListStore<Member>`, the identical
`ScrollView`/`ForEach`/`RowDivider`/`noMembersFound`/`MemberRow` body, and calls
back into `load(house)` on `.task(id: house)`.

Canada passes `houses: []` and a `House` of `Never`-like placeholder (or just
reuse `CanadaChamber` with a one-element list and hide the picker) — cleanest is
to let `houses` be empty and make `sectionTitle` ignore its argument.

Each `*MembersView.swift` shrinks to the `…MembersDestination` struct, the
config literal (the `partyColor` switch is the only real per-country content),
and a ~10-line wrapper. ~40 lines per country vs 152–166.

### 5.4 What deliberately stays per-country

- **Models** and **detail views** — real field differences, not copies.
- The **`partyColor` maps** — genuine per-country data; they move into the config
  literal but are not merged.
- The **`RepresentativesView` / `OtherLegislaturesView` wiring** and the
  `*Destination` structs — untouched, still one pair per country.
- **Map overlay / boundary** code — already separate, not in scope.

### 5.5 Rough code impact

| | Before | After |
|---|---|---|
| Stores | 6 files, ~300 lines | 1 generic, ~40 lines + 6 one-line call sites |
| Bills feed | 3 files, 474 lines | 1 generic ~150 + 3 configs ~90 |
| Members roster | 3 files, ~480 lines | 1 generic ~170 + 3 configs ~120 |
| **New country cost** | **~360 new lines (4 near-copy files)** | **~70 lines (2 config literals + 2 wrappers)** |

Net ≈ **500 fewer lines today**, and each future country in the standing task
adds a config instead of a fourth copy of every file.

---

## 6. Recommended implementation slices (follow-up subtasks)

Ordered so each builds green on its own and nothing is half-migrated across a
commit boundary:

1. **`LegislatureListStore<Element>`** — add the generic (`Services/Common/`),
   migrate the **members** path only: repoint `UKMembersView` /
   `CanadaMembersView` / `IrelandMembersView` at it via a held `service` +
   `store.load { … }` closure, delete the three `*MembersStore.swift`. Build +
   run `EagleEyeTests` (no test references these stores, so build is the gate).
2. **Bills stores onto the same generic** — migrate `UK/Canada/IrelandBillsStore`
   consumers (`*BillsFeedView` + `*BillDetailView`) to `LegislatureListStore<…Bill>`
   with `load { recentBills() }` / `detail { billDetail(…) }`, delete the three
   `*BillsStore.swift`.
3. **`LegislatureBillsFeedView` + configs** — extract the generic view + badge +
   config, reduce the three `*BillsFeedView.swift` to `Destination` + config +
   wrapper. This subsumes `*BillStatusBadge`; keep the type name exported if
   `*BillDetailView` still references it (it does — re-export via the config or a
   thin alias).
4. **`LegislatureMembersView` + configs** — same treatment for the three
   `*MembersView.swift`, including folding the `partyColor` extensions into the
   config literals.
5. **Sweep** — confirm `OtherLegislaturesView` / `RepresentativesView` still
   compile against the reduced files, delete now-dead helper extensions, update
   the Feature Summary + this doc's status line, run the full
   `xcodebuild test -scheme EagleEye`.

Stop after any slice that stops being a clear net win — e.g. if the members
config's closure soup reads worse than the 40 saved lines are worth, ship
slices 1–3 and leave slice 4 as documented-and-declined.

---

## 7. Follow-on: the world-map subdivision overlay layers

*Written 2026-09-03. **Status: fully implemented.***

The same copy-per-country pressure hit the **map** side. Each new country's
electoral-subdivision outline layer (UK constituency, Canadian riding, Dáil
constituency, Australian electorate, German Wahlkreis) added ~10 near-identical
edit sites: a `private(set) var` + an `async let …Cached()` in `MapDataStore`;
a computed passthrough + a `@State private var selected…` + a
`DistrictMapRepresentable` stored `let` + a `@Binding` + a call-site arg + a
`.sheet(item:)` in `DistrictMapView`; and a `…OverlayList` var + a `Role` case +
a `rebuildOverlays` loop + a `rendererFor` arm + a `handleTap` hit-test block +
an `overlaySignature` fragment in `DistrictMapRepresentable`. All five boundary
structs already shared one shape, so the collapse mirrors §5:

- **`SubdivisionBoundary` protocol** (`EagleEye/Models/SubdivisionBoundary.swift`)
  — `id`/`name`/`rings`/`coarseRings`/`fillPolygons`/`boundingBox`/`centroid`/
  `contains(_:)`, refining `Identifiable` with `ID == String`. All five boundary
  structs conform (one line each — every member already matched). Plus a
  `SubdivisionLayerKind` enum, one case per country.
- **`MapDataStore`** holds one
  `subdivisionBoundaries: [SubdivisionLayerKind: [any SubdivisionBoundary]]`,
  filled by iterating a static `subdivisionLoaders`
  `[(kind, () -> [any SubdivisionBoundary])]` descriptor array in one detached
  task. No per-country stored vars or `async let`s.
- **`DistrictMapView`** builds one
  `[DistrictMapRepresentable.SubdivisionLayer]` (each entry: the
  `[any SubdivisionBoundary]` for a kind + a `select` callback that boxes the
  hit into a single `@State private var selectedSubdivision: SubdivisionSelection?`
  carrying a kind-prefixed `id` and a `makeSheet: () -> AnyView` closure). One
  shared `.sheet(item: $selectedSubdivision)` replaces the five per-country
  `.sheet(item:)` modifiers. A generic `layer(_:as:sheet:)` local func keeps the
  concrete-type cast + concrete detail sheet in one place per country.
- **`DistrictMapRepresentable`** takes that `[SubdivisionLayer]` array as a
  stored `let` and drives the overlay build, one `.subdivisionOutline` `Role`,
  one `rendererFor` arm (thin unfilled `secondaryLabel` 0.75pt stroke), the
  `handleTap` world-zoom hit-test loop, and the `overlaySignature` off
  `subdivisionLayers.flatMap(\.boundaries)`.

Landed in four slices (protocol + `MapDataStore`; `DistrictMapRepresentable`
overlay/renderer path; `handleTap`; `DistrictMapView` binding/sheet plumbing),
each `xcodebuild test -scheme EagleEye` green.

The five world-zoom detail *sheet* structs in `DistrictMapSheets.swift`
(`UKConstituencyDetailSheet` / … / `GermanyWahlkreisDetailSheet`) — themselves
near-copies differing only in wording and the member lookup — collapsed the same
way into one generic **`SubdivisionDetailSheet<Boundary: SubdivisionBoundary,
Member>`** driven by a **`SubdivisionDetailConfig<Boundary, Member>`** (a `title`
`Text` builder defaulting to `Text(boundary.name)`, the subtitle /
member-role-title / spinner-label / two fallback `LocalizedStringKey`s, a
`@Sendable (String) async throws -> Member?` lookup keyed off the boundary
`name`, and `memberName` / `memberDetail` `String` extractors). Each country is
one `static var` config in a constrained extension
(`where Boundary == …, Member == …`); the `subdivisionLayers` sheet builders in
`DistrictMapView` are `AnyView(SubdivisionDetailSheet(boundary: $0, config: .ukConstituency))`.

**New country cost on the map: one `SubdivisionLayerKind` case + one
`subdivisionLoaders` line + one `subdivisionLayers` entry + one
`SubdivisionDetailConfig` static var.**
