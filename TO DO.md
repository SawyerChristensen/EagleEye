# To Do
---
## Post Launch
- [x] Modify project ReadME
- [~] "Beats the market" quantitative metric — parse each PTR PDF into transactions (ticker, buy/sell, amount range, date) + pull historical prices to compute returns vs. a benchmark *(backend job: PDF parsing + a historical price data source; moved here from 0.3)*
  - [x] Parse a PTR PDF's extracted text into structured transactions (ticker, asset name, transaction type, dates, amount range) — see `PTRDocumentParser`/`PTRTransaction`, verified against real House filings including one with a corrupted/case-scrambled font
  - [x] Add a historical stock price lookup service (free, keyless source) that returns a closing price for a ticker on a given date — see `HistoricalStockPriceService`, backed by Stooq's free CSV feed (no signup), with a lookback window to cover weekends/holidays around the requested date
  - [x] Compute an estimated per-member portfolio return from parsed transactions + historical prices, using the same start/end-of-year methodology as the existing Unusual Whales snapshot in `MarketPerformanceService` — see `EstimatedPortfolioReturnCalculator`: dollar-weights each transaction (by its disclosed amount-range midpoint) between its start/end-of-year price pair via `HistoricalStockPriceService`, purchases held to year-end and sales held from year-start, exchanges skipped
  - [x] Wire the computed return into `MarketPerformanceService` as a fallback for members not in the hand-curated snapshot, with on-device caching (PDF parsing + price lookups are expensive to redo per view) — `performance(for:houseReports:)` now falls back to `computedPerformance`, which parses the member's own House PTR filings and caches the result via `EstimatedPerformanceCache` (UserDefaults, keyed by member + year + filing docIDs so a new filing invalidates it); Senate is out of scope since the eFD portal has no stable per-filing PDF link
  - [x] Compute offline if we dont have access to third party sources like UnusualWhales — `HistoricalStockPriceService` now caches every resolved ticker/date closing price on-device (`HistoricalPriceCache`, UserDefaults), so once a price has been fetched it's reused instead of re-hit over the network; since members commonly trade the same tickers around the same start/end-of-year dates, this both cuts Stooq calls and lets the computed fallback keep working for already-cached members when Stooq is unreachable
  - [x] OpenFEC API duplication? — investigated: no duplication. `OpenFECService` (PAC/individual campaign-funder data, used by `RepresentativeDetailView`/`RepresentativesStore`) and the PTR stock-trade pipeline (`FinancialDisclosureService`/`PTRDocumentParser`/`HistoricalStockPriceService`/`EstimatedPortfolioReturnCalculator`/`MarketPerformanceService`) are separate data domains from separate government sources (FEC campaign finance vs. House Clerk/Senate eFD financial disclosures) — neither calls the other. This line was a stray note from an earlier doc reorganization that drifted under the wrong task.
  - [ ] Validate the computed returns: for a handful of well-known members, compare our computed "beats the market" figures against real public estimates from other sources (e.g. Quiver Quantitative, Capitol Trades, Unusual Whales' own published numbers, news coverage of congressional trading performance) and document how closely they line up. If our numbers are significantly off, investigate why (methodology mismatch, benchmark choice, data gaps) before considering this metric done.
- [ ] Add accessibility labeling
- [ ] Refactor the loading district detail section to just check if the variables we are loading have information in them yet. while they are nil, we should show the progress bar. When they are loaded but empty, skip displaying the section (ie, no universities in the district) or populated, show the data. Be sure to test
- [ ] Load "No representatives found" if there is some error retrieving the representatives and "Error collecting recent bill information" if there is an error loading bills. If there is an error finding representatives, offer the user to type in a zip code to load representatives with the text "On vacation? Type in your home zip code to find your representatives:"
- [ ] Review project file structure
- [x] Load information for governors — "Laws Passed" now pulls live from LegiScan (see `LegiScanService`); PAC/individual funders stay empty, no viable free API exists post-2025 OpenSecrets shutdown (see `GovernorFunderDirectory` comment)
- [ ] Add information on state legislature representatives and a state legislatures bill feed option behind a Poltica+ IAP
- [ ] Add information about other countries presidents & congresses behind a Poltica+ IAP
  - [ ] Update the map to have other countries outlines, do what google does when referencing disputed areas
  - [ ] Each country should have its flag as its outline, with the president/prime minister/king/leader of the country as the icon
  - [ ] Tapping on a country should give a country level description of its political process. This summary should roughly look the same across countries. IE similar paragraph topics
- [ ] Detect if an election is going on, default to the map view and report information about the election through the Poltica+ IAP
- [ ] Organize the project's functions and file structure for maximum maintainability and understanding
- [ ] Test if notifications work
- [ ] Organize the map code into different files with clear purposes and outline a feature for adding state flags after being zoomed out, but dont implement it. Just add filler files for that task and keep the current approach while cleaning up the files/organizing them. Keeping the project organized, modular, and maintainable is a priority
- [ ] If a district is a U around a dot, the representative could be misplaced within the dot instead of actually in their district\
- [ ] Dark mode onboarding animation?
- [ ] Reuse the onboarding animation every app open to cover while the app loads new information?
- [ ] Add timing curve to onboarding animation?

---

## ⚙️ Refactoring & Code Optimization
- [x] Maybe make enacted laws have a higher waiting in the algorithm
- [x] Apple's location is sometimes vague (for privacy) and returns the wrong representative — let the user type in a ZIP code manually as a fallback (or as an option before we even ask for location)

Include
"This product uses the Census Bureau Data API but is not endorsed or certified by the Census Bureau." somewhere in the app

---

## 🔁 Standing task (repeatable — read carefully before picking)
- [ ] Review the whole project for improvement opportunities and new feature ideas. This task is a permanent fixture at the bottom of the list, not a one-and-done item — it will only ever be reached once every other task above it is checked off or blocked, i.e. it's filler for otherwise-idle runs. Each time you pick it: look at the project from a fresh angle (code quality/tech debt, UX polish, missing features vs. competitors, accessibility, performance, monetization, localization gaps, App Store positioning — vary the angle across picks), then add 1-3 new concrete, actionable "- [ ]" tasks to the appropriate section(s) above based on what you find. After adding those, leave THIS line exactly as "- [ ]" — do NOT check it off — so it remains available to be picked again the next time the rest of the list is exhausted.
