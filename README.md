<img align="right" width="128" height="128" alt="PoliticaAppIcon" src="https://github.com/user-attachments/assets/da45cd10-56a1-4a65-b4f6-281acd619029" style="background-color: transparent;" />

**Politica** is an iOS app that brings transparency and accessibility to US politics. It helps users track Congress, monitor their local representatives, follow the money behind political campaigns, and explore an interactive map of every congressional district.

## Features

* **Local Representative Tracking:** See who represents you — your House member, both senators, and your state's governor — based on your location (precise location, approximate location, or a manually entered ZIP code).
* **Legislative Activity Feed:** A ranked feed of recent bills, weighted by how far each got (introduced → committee → passed a chamber → president's desk → enacted) and by recency, including notable bills that failed. Searchable by title, description, progress, and topic.
* **Bill Detail & Roll Calls:** Full bill summaries with House and Senate roll-call tallies, your representatives' votes surfaced first, and bill bookmarking with local notifications when a bookmarked bill's status changes.
* **Where You Stand:** Mark any bill Support or Oppose. Politica scores how often each of your representatives voted the way you would have — on their profile, on the Your Reps list, and on a shareable Your Scorecard — comparing only votes on final passage. Stances never leave the device.
* **Contact Your Reps:** From any bill, call or visit the site of each of your members with a ready-to-read script that reflects your stance and whether that member's chamber still has a vote ahead.
* **Plain-English Explainers:** On devices with Apple's on-device language model (iOS 26+), any bill's official summary can be restated in everyday language — key points and who it affects — generated entirely on the phone.
* **Follow Topics:** Pick the policy areas you care about; the feed gets a "Following" filter and you're alerted when a bill in one of them passes a chamber, reaches the president, or becomes law.
* **Home Briefing & Alerts:** The feed opens with what's on the House floor this week (live from the Clerk's schedule), whether Congress is in recess and when it's back, an election countdown, and your delegation's latest votes; optional notifications tell you when one of your members casts a new vote. While an election is running it also lists the early-voting sites and ballot drop boxes nearest you — those are county-wide, so the closest one genuinely works — and links to your state's official finder for the Election Day polling place, which is assigned by precinct and can't be answered by distance.
* **Representative Profiles:** Three tabs per representative — About (committees, sponsored/cosponsored bills, office contact info, social media), Votes (full voting history), and Money (supporting PACs).
* **Governor Profiles:** Your state's governor, with a "Laws Passed" section pulled live from LegiScan covering everything enacted in the current legislative session.
* **State Legislatures (parked in the current build):** Your state's legislators and the bills they're working on, live from LegiScan. The two rows that open them on the Representatives tab are commented out for 1.1; the screens and the LegiScan feeds are intact.
* **Campaign Finance & Trading Transparency:** Top PAC and individual funders (via OpenFEC), plus a trading-activity indicator built from House Periodic Transaction Reports and the Senate eFD portal.
* **Interactive Congressional Map:** Explore every U.S. congressional district as colored outlines across the country. The map opens centered on your district, and tapping any district reveals who represents it alongside demographic data — population, primary industries, average income, and local universities. During an election, green dots mark early-voting sites and ballot drop boxes near you (tap one for hours and directions). Zooming out swaps to the state tier: each state is tinted by its governor's party and carries a governor pin, and tapping a state opens that governor's profile.
* **Other Legislatures (parked in the current build):** A hub covering ten national parliaments — the UK, Canada, Ireland, Australia, Germany, Brazil, the Netherlands, Sweden, Norway, and France — each with a full member roster and a bill / legislative-process feed pulled live from that country's official open-data API, plus a subdivision overlay on the map (single-member districts where they exist, electoral regions elsewhere). The entry points to this hub are commented out in the current build while the release focuses on U.S. representatives, governors and the map; the code is intact.
* **Widgets:** A Top Bill widget that deep-links straight into the bill's detail screen, and an Election Countdown widget for the Home Screen and Lock Screen.
* **Offline Support:** Bills, bill details/roll-calls, the full representative delegation (committees, contact info, funders, trading activity, voting history), and map boundaries/demographics are cached on-device for offline viewing once loaded.
* **Privacy First:** Location is resolved entirely on-device and never collected or transmitted — ZIP-code entry works without granting location access at all.
* **Localization:** English, Spanish, German, Brazilian Portuguese, Dutch, Swedish, Norwegian Bokmål, and French (with a Canadian French variant).

## Tech Stack

* **Platform:** iOS 18+
* **Language:** Swift
* **Frameworks:** SwiftUI, MapKit, WidgetKit
* **Data Sources:**
  * [Congress.gov API](https://api.congress.gov/sign-up/) — bills, member data, House roll calls
  * senate.gov roll-call XML — Senate roll calls (Congress.gov roll calls are House-only). Senate.gov's CDN answers some networks with 403 "Access Denied" for every page — many outside the U.S., none of the U.S. ones probed on 2026-12-21 — so senators' profiles and bill screens say when their votes couldn't be loaded rather than showing an empty record
  * [LegiScan API](https://legiscan.com/legiscan) — state legislative session data powering governors' "Laws Passed" section
  * [OpenFEC API](https://api.open.fec.gov/developers/) — campaign finance / top funders
  * House Clerk financial disclosure index (on-device ZIP/TSV parsing) and efdsearch.senate.gov — trading-activity disclosures
  * Apple's `CLGeocoder`/Census geocoding — representative lookup by location
  * [Google Civic Information API](https://developers.google.com/civic-information) — early-voting sites and ballot drop boxes in the home briefing, carrying the [Voting Information Project](https://www.votinginfoproject.org/)'s data collected from election officials (free key, 25,000 queries/day)
  * [U.S. Census Bureau Data API](https://www.census.gov/data/developers/data-sets.html) — congressional-district demographics powering the interactive map (population, primary industries, and average income from the ACS 5-year estimates; requires a free API key), plus the keyless [Census geocoder](https://geocoding.geo.census.gov/), [TIGERweb](https://tigerweb.geo.census.gov/) place geometry, and Population Estimates Program city populations
  * Bundled Census Bureau congressional-district outlines for the 119th and 120th Congresses (cartographic file `cb_2025_us_cd119_5m`, plus TIGERweb's 120th-Congress layer for the states that redrew), built by `tools/congressional_districts.py` — the map draws the lines of the Congress whose members it shows
  * National-parliament open-data APIs powering the "Other Legislatures" hub — [UK Parliament](https://developer.parliament.uk/) (`members-api` / `bills-api`), Canada's [LEGISinfo](https://www.parl.ca/legisinfo/) + ourcommons.ca, the [Houses of the Oireachtas API](https://api.oireachtas.ie/) (Ireland), [TheyVoteForYou](https://theyvoteforyou.org.au/api/) (Australia, free API key), the [Bundestag DIP API](https://dip.bundestag.de/%C3%BCber-dip/hilfe/api) (Germany, published key), Brazil's [Câmara dos Deputados Dados Abertos](https://dadosabertos.camara.leg.br/), the [Tweede Kamer open data](https://opendata.tweedekamer.nl/) (Netherlands), [data.riksdagen.se](https://data.riksdagen.se/) (Sweden), [data.stortinget.no](https://data.stortinget.no/) (Norway), and [nosdeputes.fr](https://www.nosdeputes.fr/api) (France)
  * Bundled simplified electoral-boundary GeoJSON for each of those ten countries — the subdivision outlines drawn on the world-zoom map

## Getting Started

### Prerequisites
* macOS running Xcode 26+
* iOS 18.0+ deployment target
* A free [Congress.gov API key](https://api.congress.gov/sign-up/); optionally a free [OpenFEC API key](https://api.data.gov/signup/) for the Top Funders section, a free [Census Bureau API key](https://api.census.gov/data/key_signup.html) for the map's district demographics, a free [LegiScan API key](https://legiscan.com/legiscan) for governors' "Laws Passed" section, and — for the parked Germany and Australia screens — the Bundestag's [published DIP key](https://dip.bundestag.de/%C3%BCber-dip/hilfe/api) and a free [TheyVoteForYou key](https://theyvoteforyou.org.au/api/); optionally a free [Google Civic Information API key](https://console.cloud.google.com/apis/library/civicinfo.googleapis.com) for the briefing's "Voting near you" card. The other seven "Other Legislatures" countries use keyless APIs.

### Installation
1.  Clone the repository.
2.  Open `EagleEye.xcodeproj` in Xcode.
3.  Duplicate `EagleEye/Secrets.example.plist`, rename the copy to `Secrets.plist`, and add your Congress.gov API key (and the OpenFEC, Census Bureau, LegiScan, Bundestag DIP, and Google Civic keys, if you have them).
4.  Select your target simulator or device and hit **Build and Run** (`Cmd + R`).

Without a `Secrets.plist` key, the app falls back to bundled sample data.

### (See included `TO DO.md` for the project roadmap)

Every hand-curated snapshot the app ships (world leaders, country political-process profiles, the "Beats the Market" figures, governors, elections, and the bundled boundary datasets) is catalogued in [`docs/CuratedDataInventory.md`](docs/CuratedDataInventory.md), with upstream sources and refresh cadences for periodic freshness passes.
