<img align="right" width="128" height="128" alt="PoliticaAppIcon" src="https://github.com/user-attachments/assets/da45cd10-56a1-4a65-b4f6-281acd619029" style="background-color: transparent;" />

**Politica** is an iOS app that brings transparency and accessibility to US politics. It helps users track Congress, monitor their local representatives, follow the money behind political campaigns, and explore an interactive map of every congressional district.

## Features

* **Local Representative Tracking:** See who represents you — your House member, both senators, and your state's governor — based on your location (precise location, approximate location, or a manually entered ZIP code).
* **Legislative Activity Feed:** A ranked feed of recent bills, weighted by how far each got (introduced → committee → passed a chamber → president's desk → enacted) and by recency, including notable bills that failed. Searchable by title, description, progress, and topic.
* **Bill Detail & Roll Calls:** Full bill summaries with House and Senate roll-call tallies, your representatives' votes surfaced first, and bill bookmarking with local notifications when a bookmarked bill's status changes.
* **Representative Profiles:** Three tabs per representative — About (committees, sponsored/cosponsored bills, office contact info, social media), Votes (full voting history), and Money (supporting PACs).
* **Governor Profiles:** Your state's governor, with a "Laws Passed" section pulled live from LegiScan covering everything enacted in the current legislative session.
* **Campaign Finance & Trading Transparency:** Top PAC and individual funders (via OpenFEC), plus a trading-activity indicator built from House Periodic Transaction Reports and the Senate eFD portal.
* **Interactive Congressional Map:** Explore every U.S. congressional district as colored outlines across the country. The map opens centered on your district, and tapping any district reveals who represents it alongside demographic data — population, primary industries, average income, and local universities. Zooming out brings in a state tier: each state is tinted by its governor's party and carries a governor pin, and tapping a state opens that governor's profile.
* **Home Screen Widget:** A widget that surfaces the top bill in Congress and deep-links straight into its detail screen when tapped.
* **Offline Support:** Bills, bill details/roll-calls, the full representative delegation (committees, contact info, funders, trading activity, voting history), and map boundaries/demographics are cached on-device for offline viewing once loaded.
* **Privacy First:** Location is resolved entirely on-device and never collected or transmitted — ZIP-code entry works without granting location access at all.
* **Localization:** English and Spanish.

## Tech Stack

* **Platform:** iOS 17+
* **Language:** Swift
* **Frameworks:** SwiftUI, MapKit, WidgetKit
* **Data Sources:**
  * [Congress.gov API](https://api.congress.gov/sign-up/) — bills, member data, House roll calls
  * senate.gov roll-call XML — Senate roll calls (Congress.gov roll calls are House-only)
  * [LegiScan API](https://legiscan.com/legiscan) — state legislative session data powering governors' "Laws Passed" section
  * [OpenFEC API](https://api.open.fec.gov/developers/) — campaign finance / top funders
  * House Clerk financial disclosure index (on-device ZIP/TSV parsing) and efdsearch.senate.gov — trading-activity disclosures
  * Apple's `CLGeocoder`/Census geocoding — representative lookup by location
  * [U.S. Census Bureau Data API](https://www.census.gov/data/developers/data-sets.html) — congressional-district demographics powering the interactive map (population, primary industries, and average income from the ACS 5-year estimates; requires a free API key), plus the keyless [Census geocoder](https://geocoding.geo.census.gov/), [TIGERweb](https://tigerweb.geo.census.gov/) place geometry, and Population Estimates Program city populations
  * Bundled Census Bureau cartographic boundary files (`cb_2022_us_cd118_5m`) — the congressional-district outlines drawn on the map

## Getting Started

### Prerequisites
* macOS running Xcode 16+
* iOS 17.0+ deployment target
* A free [Congress.gov API key](https://api.congress.gov/sign-up/); optionally a free [OpenFEC API key](https://api.data.gov/signup/) for the Top Funders section, a free [Census Bureau API key](https://api.census.gov/data/key_signup.html) for the map's district demographics, and a free [LegiScan API key](https://legiscan.com/legiscan) for governors' "Laws Passed" section

### Installation
1.  Clone the repository.
2.  Open `EagleEye.xcodeproj` in Xcode.
3.  Duplicate `EagleEye/Secrets.example.plist`, rename the copy to `Secrets.plist`, and add your Congress.gov API key (and OpenFEC, Census Bureau, and LegiScan keys, if you have them).
4.  Select your target simulator or device and hit **Build and Run** (`Cmd + R`).

Without a `Secrets.plist` key, the app falls back to bundled sample data.

### (See included `TO DO.md` for the project roadmap)

Every hand-curated snapshot the app ships (world leaders, country political-process profiles, the "Beats the Market" figures, governors, elections, and the bundled boundary datasets) is catalogued in [`docs/CuratedDataInventory.md`](docs/CuratedDataInventory.md), with upstream sources and refresh cadences for periodic freshness passes.
