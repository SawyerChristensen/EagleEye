# International Expansion — Candidate Country Research

*Working doc for the standing "implement Politica for another country" task in `TO DO.md`.*
*Written 2026-09-02. **Status (2026-09-10):** the UK, Canada, Ireland, Australia, Germany,
Brazil, Netherlands, Sweden, Norway, and France builds have all shipped — full in-app member roster + bill feed UI, bundled constituency/
riding/electorate/Wahlkreis/federal-unit/province boundary overlays with world-zoom tap-to-detail, all
reachable through the `OtherLegislaturesView` hub behind `PoliticaPlusGate`. Australia's roster needs a
free TheyVoteForYou API key (a human-only step) and has no keyless federal bills source, so
both of its feeds surface their empty/error state until a key / source is supplied. Germany's
DIP-backed feeds (`BundestagParliamentService` over `search.dip.bundestag.de/api/v1`) need
the Bundestag's published public DIP key configured, and DIP publishes no per-member
namentliche-Abstimmung breakdown, so the votes call surfaces its unavailable state. The
German-language i18n pass shipped a full `de` String Catalog translation. Brazil's
`BrazilCongressService` runs against the keyless Câmara dos Deputados open-data API
(`dadosabertos.camara.leg.br`) — no human step — with a bundled 27-unit (26 states + DF)
boundary overlay and a `pt-BR` String Catalog translation; the Senado Federal is deferred.
The Netherlands' `TweedeKamerService` runs against the keyless Tweede Kamer OData API
(`gegevensmagazijn.tweedekamer.nl/OData/v4/2.0`) — no human step — with a bundled 12-province
context overlay and an `nl` String Catalog translation; the Eerste Kamer is deferred.
Sweden's `RiksdagService` runs against the keyless Riksdag open-data API
(`data.riksdagen.se`) — no human step — with a bundled 21-county (län) context overlay
and an `sv` String Catalog translation; the Riksdag is unicameral, so no upper chamber
is deferred. Norway's `StortingService` runs against the keyless Storting open-data API
(`data.stortinget.no/eksport`) — no human step — with a bundled 19-valgdistrikt (pre-2020
fylke) context overlay and an `nb` String Catalog translation; the Storting has been
formally unicameral since 2009, so no upper chamber is deferred. France's
`AssembleeNationaleService` runs against the keyless `nosdeputes.fr` REST wrapper — no human
step — with a bundled 577-circonscription single-member overlay (world-zoom tap resolves the
sitting député) and an `fr` String Catalog translation; the Sénat is deferred.*

## Definition of done for a region

**A country is not shipped until its own language ships with it.** A per-country branch is
`- [x]` only once all of these have landed:

1. **Data + UI** — service, models, member roster, bill feed, boundary overlay, and an
   `OtherLegislaturesView` hub entry.
2. **`knownRegions`** — every official language of that country added to `knownRegions` in
   `EagleEye.xcodeproj/project.pbxproj`.
3. **Full catalog coverage** — a `stringUnit` for each of those languages on **every** key
   in `EagleEye/Localizable.xcstrings` *and* `EagleEye/InfoPlist.xcstrings`.

Point 3 says *every key*, not "every key that already carries the other languages". That
second phrasing is what the `de` / `pt-BR` / `nl` / `sv` / `nb` passes were each written
against, and it is self-perpetuating: a key added after the last pass never enters the set,
so every later language inherits the same hole. As of 2026-09-03 that hole is 118 of 373
keys untranslated in all six non-English languages simultaneously — the identical set in
each. Translate against the full key list, and treat any key the source language gained
since the previous pass as part of the work.

A country with more than one official language needs each of them, not just the most
convenient one: Canada is `en` + `fr`, not `en` alone. Where a language differs meaningfully
by country, use the regional tag (`fr-CA` alongside `fr`, as `pt-BR` is already used).

A region whose language work is incomplete stays `- [~]` with the outstanding i18n subtask
listed under it. It is not done.

## What "implementable" means here

The current app is built entirely around four data primitives that `CongressService`
and friends pull from Congress.gov / other U.S. sources:

- **Members** — a person, their party, the geographic seat they hold.
- **Districts / seats** — a drawable geographic boundary tied to one member (drives the map).
- **Bills** — an identifier, title, sponsor, status/stage, plain-language summary.
- **Votes** — roll-call results, per-member positions.

A country is "easy" to the extent its national legislature publishes all four of these
through a **stable, documented, machine-readable interface** (official REST/OData API or
maintained bulk downloads) that a `FooLegislatureService` can consume the same way
`CongressService` consumes Congress.gov. It is "hard" to the extent the data must be
scraped, is paywalled, is scattered across chambers with no common schema, or needs
heavy localization before any of it is user-facing.

Scoring axes (1–5, higher = better):

| Axis | Meaning |
|---|---|
| **API** | Maturity of an official, documented, machine-readable interface for members + bills + votes |
| **Model fit** | How closely the country's system maps onto the existing member/district/bill/vote model |
| **Localization** | How little translation / i18n work is needed before launch (5 = English-native) |
| **Market** | Size + civic-tech engagement of the English-or-target-language audience |

## Ranked shortlist

| Rank | Country | API | Model fit | Localization | Market | Notes |
|---:|---|:--:|:--:|:--:|:--:|---|
| 1 | **United Kingdom** | 5 | 5 | 5 | 4 | Best overall by a wide margin |
| 2 | **Canada** | 4 | 5 | 4 | 3 | Westminster twin of the UK; bilingual EN/FR |
| 3 | **Ireland** | 5 | 4 | 5 | 2 | Superb modern API, small market |
| 4 | **Australia** | 3 | 5 | 5 | 3 | English + Westminster, but data is more bulk/scrape than clean API |
| 5 | **Germany** | 4 | 3 | 2 | 4 | Official Bundestag DIP API; needs German i18n |
| 6 | **Brazil** | 5 | 3 | 2 | 5 | Outstanding open API, huge market, Portuguese i18n |
| 7 | **Netherlands** | 5 | 3 | 2 | 2 | Very complete OData portal, small non-English market |
| 8 | **Sweden / Norway** | 5 | 3 | 2 | 1 | Best-in-class open data, tiny markets |
| 9 | **France** | 3 | 3 | 2 | 4 | Rich open data but bulk-file oriented, French i18n |
| 10 | **European Parliament** | 4 | 2 | 3 | 4 | Multi-country audience, but supranational model is a poor fit for a "your representatives" app |

### Data-source pointers (for whoever picks up subtask 2)

- **UK** — `members-api.parliament.uk` (MPs, parties, constituencies), `bills-api.parliament.uk`
  (bills + stages), `commonsvotes-api.parliament.uk` / `lordsvotes-api.parliament.uk`
  (division results), Hansard API for debate text. All keyless JSON. Constituency boundary
  GeoJSON is published by the ONS Open Geography Portal.
- **Canada** — `ourcommons.ca` XML exports (members, votes) + LEGISinfo JSON/XML
  (`parl.ca/legisinfo`); riding boundaries from Elections Canada / StatCan.
- **Ireland** — `api.oireachtas.ie` — one clean, documented REST API covering members,
  bills, divisions, debates.
- **Australia** — `aph.gov.au` datasets + `legislation.gov.au` API; more assembly required.
- **Germany** — `dip.bundestag.de/api` (registration key), covers Vorgänge / Drucksachen /
  Plenarprotokolle / members; Abgeordnetenwatch has a supplementary open API.
- **Brazil** — `dadosabertos.camara.leg.br` (Câmara) + `legis.senado.leg.br` (Senado),
  both full REST APIs.

## Recommendation: start with the United Kingdom

**Why the UK is the top pick:**

1. **Zero localization cost.** English-native, so the entire summary/label/onboarding
   surface ships as-is. Every other large market on the list needs a translation pass
   before it's usable.
2. **First-class API surface that mirrors what the app already consumes.** The UK
   Parliament's `members-api`, `bills-api`, and `commonsvotes-api` are modern, keyless,
   well-documented JSON APIs — a near drop-in analogue to how `CongressService` talks to
   Congress.gov. No scraping, no bulk-file ETL.
3. **The data model barely changes.** Westminster maps cleanly onto the existing
   primitives: constituency ≈ district, MP ≈ representative, bill stages ≈ bill status
   pipeline, Commons divisions ≈ roll-call votes. The map layer already knows how to draw
   district polygons from GeoJSON, and ONS publishes constituency boundaries in exactly
   that form.
4. **Proven demand.** mySociety's TheyWorkForYou has run on this exact dataset for ~20
   years, demonstrating the data is complete and stable enough to build a consumer app on.
5. **Large, civically engaged market** (~68M population, high political-news consumption,
   established open-data culture).

**Second choice: Canada** — the same Westminster model and mostly the same ease, one notch
down only because the data comes more from XML exports than a single clean API, and
bilingual EN/FR support is expected there rather than optional.

## Next steps (tracked as subtasks under the standing task in `TO DO.md`)

1. ~~Research & rank candidate countries~~ — this document.
2. ~~United Kingdom~~ — shipped (service, roster + bill feed UI, ONS constituency overlay,
   tap-to-detail, `OtherLegislaturesView` entry point).
3. ~~Canada~~ — shipped (LEGISinfo + ourcommons.ca, roster + bill feed UI, riding overlay,
   tap-to-detail, hub entry point).
4. ~~Ireland~~ — shipped (`api.oireachtas.ie`, roster + bill feed UI, Dáil constituency
   overlay, tap-to-detail, hub entry point).
5. ~~Australia~~ — shipped (`AustraliaParliamentService` over TheyVoteForYou for
   members/divisions + AEC electorate boundary overlay, roster + bill feed UI,
   tap-to-detail, hub entry point). Needs a human to add a free TheyVoteForYou API key;
   no keyless federal bills source, so the bill feed shows its error state.
6. ~~Germany~~ — shipped (`BundestagParliamentService` over the DIP API `/person` + `/vorgang`,
   roster + bill feed UI, Bundestagswahlkreis boundary overlay, tap-to-detail, hub entry
   point; full `de` String Catalog i18n pass). Needs a human to configure the Bundestag's
   published public DIP key; DIP exposes no per-member roll-call breakdown, so `recentVotes`
   throws and no vote UI is surfaced.
7. ~~Brazil~~ — shipped (`BrazilCongressService` over the keyless Câmara dos Deputados
   open-data API `dadosabertos.camara.leg.br`, roster + bill feed UI, 27-unit federal-unit
   boundary overlay, tap-to-detail, hub entry point; full `pt-BR` String Catalog i18n pass).
   The Senado Federal (separate API) is deferred to its own later subtask.
8. New Zealand was the intended next pick (Westminster, English, small market) but is
   **deferred**: its Parliament Open Data API (Azure APIM at `api.parliament.nz`, dev
   portal `data.parliament.nz`) needs a subscription key that is not currently being
   granted to new applicants, and the only visible API is Hansard — no keyless
   member/bill/vote source.
9. ~~Netherlands~~ — shipped (shortlist #7). `TweedeKamerService` over the keyless Tweede
   Kamer OData API (`gegevensmagazijn.tweedekamer.nl/OData/v4/2.0` — `Persoon`/`Fractie`
   for members, `Zaak`/`Wetgeving` for bills, `Besluit`/`Stemming` for votes), roster +
   bill feed UI, 12-province context boundary overlay, tap-to-detail, `OtherLegislaturesView`
   hub block; full `nl` String Catalog i18n pass. Model-fit note: 150 seats elected
   nationwide by open-list PR (no districts), so the map layer is the 12 provincies, not
   constituencies; the Eerste Kamer is deferred to its own later subtask.
10. ~~Sweden~~ — shipped (shortlist #8). `RiksdagService` over the keyless Riksdag open-data
    API (`data.riksdagen.se` — `/personlista/` for members, `/dokumentlista/?doktyp=prop`
    for bills, `/voteringlista/` for votes), roster + bill feed UI, 21-county (län) context
    boundary overlay, tap-to-detail, `OtherLegislaturesView` hub block; full `sv` String
    Catalog i18n pass. Model-fit note: 349 seats filled by party-list PR across 29
    multi-member valkretsar grouped on the 21 counties (no single-member districts), so the
    map layer is the counties, not constituencies; the Riksdag is unicameral, so no upper
    chamber is deferred.
11. ~~Norway~~ — shipped (shortlist #8, the other half of "Sweden / Norway").
    `StortingService` over the keyless `data.stortinget.no/eksport` open-data API
    (`/dagensrepresentanter` for members, `/saker` + `/sak` for cases/bills, `/voteringer` +
    `/voteringsresultat` for the aggregate tally + per-representative roll), roster + bill
    feed UI, 19-valgdistrikt (pre-2020 fylke) context boundary overlay, tap-to-detail,
    `OtherLegislaturesView` hub block; full `nb` String Catalog i18n pass. Model-fit note:
    169 seats filled by party-list PR across 19 multi-member electoral districts
    (valgdistrikter) coinciding with the pre-2020 counties (fylker) — no single-member
    districts — so the map layer is the valgdistrikter, not constituencies; the Storting has
    been formally unicameral since 2009, so no upper chamber is deferred.
12. ~~France~~ — shipped (shortlist #9). `AssembleeNationaleService` over the keyless
    `nosdeputes.fr` REST wrapper (`/deputes/enmandat/json` for members,
    `/{legislature}/dossiers/json` for legislative dossiers, `/{legislature}/scrutins/json` +
    `/{legislature}/scrutin/{numero}/json` for scrutins), roster + bill feed UI,
    577-circonscription single-member boundary overlay with a world-zoom tap resolving the
    sitting député, `OtherLegislaturesView` hub block (and a `.france` case in
    `HomeFeedLegislature` so a device in the `FR` region reads the Assemblée nationale feed
    for free); full `fr` String Catalog i18n pass. Model-fit note: the 577 députés are
    elected from single-member circonscriptions législatives by two-round majority vote, so
    the map layer is real single-member districts; the Sénat is a deferred upper chamber.
13. Next pick — a candidate from the shortlist not yet built (see the ranked table above).
