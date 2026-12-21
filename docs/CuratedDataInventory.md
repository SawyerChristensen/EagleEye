# Curated Data Inventory

A single checklist of every **hand-curated snapshot** the app ships — data that
is typed into source (or bundled as a static file) rather than fetched live, and
that therefore drifts out of date until someone revisits it. Periodic
freshness/refresh passes should work from this table instead of re-discovering
these datasets from scattered header comments.

Each snapshot's own file header carries the authoritative "how to update" notes;
this doc is the index, not a replacement for those.

Every snapshot in the first table exposes a `lastVerified` (or `curatedAsOf`)
date constant. `CuratedDirectoryFreshnessTests` fails once any of them is more
than six months old — that failing test is the signal to run a refresh pass.
After re-auditing a table, bump its constant and update the "Last audited"
column below.

> **Scope note.** Several `*Directory.swift` types in `Services/Location/` and
> `Services/Representatives/` have "Directory" in the name but are **not**
> curated — they are on-disk caches in front of a live API. Those are listed in
> the second table so a refresh pass can positively skip them.

---

## Hand-curated snapshots (need periodic manual refresh)

| Dataset (file) | What it holds | Upstream source | Last audited | Rough refresh cadence |
| --- | --- | --- | --- | --- |
| `Services/Map/CountryLeaderDirectory.swift` | Current head of state/government (name + title) for ~168 bundled countries, keyed by ISO-3 | Manual research; no free/keyless world-leaders API exists. Has a `lastVerified` constant (currently Aug 2026) surfaced in `CountryDetailSheet` | Aug 2026 (`lastVerified`) | Every 3–6 months — leaders change often (elections, coups, resignations, reshuffles) |
| `Services/Map/CountryPoliticalProfileDirectory.swift` | Four-topic political-process summary (government type, executive, legislature, judiciary) for ~168 bundled countries | Manual research. Has a `lastVerified` constant (currently Aug 2026) surfaced in `CountryDetailSheet` | Aug 2026 (`lastVerified`) | Yearly — government *structure* changes slowly, but transitional/military-ruled entries (Syria, Myanmar, Sahel states, etc.) need watching |
| `Services/Map/CountryFlagDirectory.swift` | ISO 3166-1 alpha-3 → alpha-2 map for ~174 bundled countries (used to render flag emoji as pattern fills) | ISO 3166-1. Effectively static. Has a `lastVerified` constant | 2026-09-04 (`lastVerified`) | Only when `WorldBoundaries.json`'s country set changes, or a country's ISO code changes (rare) |
| `Services/Finance/MarketPerformanceService.swift` (`records`) | ~12 hand-entered per-member year-end portfolio-return figures ("Beats the Market") for the 2025 report year | [Unusual Whales congressional-trading report](https://unusualwhales.com/congress-trading-report-2025). Has `year` + `lastVerified` (Aug 2026, also rendered as the `curatedSnapshotAsOf` UI string) constants shown in the UI | Aug 2026 (`lastVerified`) | Yearly — bump `year`, `benchmarkPercent`, `sourceURL`, `lastVerified` and re-enter `records` when the next year-end report lands. Members not in `records` fall back to an in-app computed estimate |
| `Services/Common/ElectionDirectory.swift` | Scheduled U.S. federal elections (2026 midterm, 2028 presidential) keyed by ISO-3 | U.S. federal election calendar is fixed by law (Art. I / 20th Amendment); dates are stable years out. Has a `lastVerified` constant | 2026-09-04 (`lastVerified`) | After each federal election, add the next cycle. Other countries deliberately excluded (snap elections would go stale too fast) |
| `Services/Common/CongressCalendarDirectory.swift` | When each chamber of Congress is in recess. **Mostly self-maintaining:** `CongressCalendarLive` refreshes daily from the Senate's per-year schedule XML (which *replaces* the curated Senate list for any year it has) and from house.gov's legislative-activity calendar (a scraped fallback for dates the curated House calendar doesn't cover). The curated part is the House's in-session days for mid-Sep → Dec 17 2026 and the Senate's 2026 periods as an offline fallback | Senate: `senate.gov/legislative/<year>_schedule.xml` (live) / the same schedule's HTML page (curated copy). House: the Majority Leader's 2026 calendar PDF, edition updated Sep 16 2026 — it overrides house.gov where they disagree (Oct 1) | 2026-09-18 (`lastVerified`) | Optional from 2027: transcribe the Majority Leader's new House calendar each December for day-level precision (`CongressCalendarTests.curatedHouseCalendarStillCoversToday` fails as the nudge). Without it the House side still works off house.gov, a month or two ahead |
| `Services/Representatives/GovernorDirectory.swift` | All 50 current U.S. state governors (name, party, state, portrait URL), plus `incoming` governors-elect who take over on their swearing-in day | Manual list; no free federal API for state executives. Portraits from the [NGA governors directory](https://www.nga.org/governors/). Has a `lastVerified` constant | 2026-12-20 (`lastVerified`) | After any gubernatorial election, add winners to `incoming`; after a resignation/succession, replace the state's entry in `seated` |
| `Services/Representatives/GovernorFunderDirectory.swift` | **Intentionally empty** — top PAC / individual funders for governor profiles | No free, uniform 50-state campaign-finance source since OpenSecrets' API shut down 2025-04-15 (FollowTheMoney folded in, unmaintained) | 2026-08-18 (git) | Only revisit if a viable free all-states campaign-finance API appears; until then every state correctly shows an empty state |

---

## Bundled geographic datasets (static; refresh only on redistricting / dataset revision)

| Dataset (file) | What it holds | Upstream source | Refresh cadence |
| --- | --- | --- | --- |
| `EagleEye/Resources/WorldBoundaries.json` (`Models/CountryBoundary.swift`) | ~177 country outlines | Natural Earth public-domain 1:110m "Admin 0 – Countries" ([naturalearthdata.com](https://www.naturalearthdata.com/)) | Only on a Natural Earth release or a sovereignty change |
| `EagleEye/Resources/DisputedBorders.json` (`Models/DisputedBorder.swift`) | ~34 disputed border lines (Line of Control, Western Sahara, Crimea/Donbas, Golan, Nagorno-Karabakh, …) | Natural Earth public-domain 1:50m "Admin 0 – Boundary Lines (Disputed Areas)" | Only on a Natural Earth release |
| `EagleEye/Resources/CongressionalDistricts.json` + `CongressionalDistricts119.json` (`Models/CongressionalDistrictMap.swift`) | U.S. House district outlines: the 120th Congress in full, and the 119th's lines for the nine states that redrew for the 120th (AL, CA, FL, LA, NC, OH, TN, TX, UT). The map draws the one matching its House roster's Congress | Census Bureau: cartographic file `cb_2025_us_cd119_5m`; the redrawn states' 120th lines from TIGERweb `tigerWMS_Current` layer 54, clipped to that file's shoreline. Regenerate with `tools/congressional_districts.py` | Before each new Congress convenes, and on any mid-decade redraw. Re-run with `--newest-cartographic` once the Bureau publishes `cb_2026_us_cd120_5m` (a 404 on 2026-12-21). The district sheet's ACS figures (`CongressionalDistrictMap.acsVintage`, the 2024 5-year edition on 119th lines) are left out for redrawn states until an edition on 120th lines exists |
| `EagleEye/Resources/StateBoundaries.json` | U.S. state outlines | Census Bureau cartographic boundary files | Effectively never |
| `EagleEye/Resources/UKConstituencyBoundaries.json` | UK Commons constituency outlines | ONS boundary data | On UK boundary review (last: 2023 review, used at the 2024 GE) |
| `EagleEye/Resources/CanadaRidingBoundaries.json` | Canadian federal riding outlines | Elections Canada | On federal redistribution (last: 2023 representation order) |
| `EagleEye/Resources/IrelandConstituencyBoundaries.json` | Dáil constituency outlines | Tailte Éireann | On each Electoral Commission constituency review |
| `EagleEye/Resources/AustraliaElectorateBoundaries.json` | Australian federal electorate outlines | AEC | On each AEC redistribution |
| `EagleEye/Resources/GermanyWahlkreisBoundaries.json` | German Bundestag constituency (Wahlkreis) outlines | 2025 federal election constituency set (299) | Before each Bundestag election |

---

## Not curated — live-API-backed caches (a refresh pass can skip these)

Listed here only because their names or the freshness-review task might suggest
otherwise. Each keeps its data current automatically; there is nothing to hand-edit.

| File(s) | Why it's not a curated snapshot |
| --- | --- |
| `Services/Representatives/NationalHouseDirectory.swift`, `NationalSenateDirectory.swift` | Fetch the full roster live from `CongressService` (Congress.gov API) once per session; persist only as an offline cache |
| `Services/Location/DistrictCityDirectory.swift`, `DistrictDemographicsDirectory.swift`, `DistrictIndustryDirectory.swift`, `DistrictPopulationDirectory.swift`, `DistrictUniversityDirectory.swift` | On-disk caches in front of the Census Bureau / Education Data Portal services; data comes from those APIs, not from source |
| `Services/Location/StateCityDirectory.swift`, `StateIndustryDirectory.swift`, `StatePopulationDirectory.swift`, `StateUniversityDirectory.swift` | Same — per-state caches over the same live services |
| `Services/Location/StateFlagDirectory.swift` | Serves bundled flag assets with a Wikimedia `Special:FilePath` network fallback; the alpha catalog is static image data, not a data snapshot |

---

*Keep this file in sync when adding a new curated dataset or converting one to a
live source.*
