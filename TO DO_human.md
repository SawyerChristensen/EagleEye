# Politica — Human To Do

Things only a person can do: registering accounts and API keys, App Store Connect, artwork, real-device checks, product decisions.
Each `##` heading matches a feature in `TO DO.md`. Check a box when it's done and auto-dev takes it from there.

---

## Germany & Australia API keys
- [ ] Register a Bundestag DIP API key and add it to `EagleEye/Secrets.plist` as `BundestagDIPAPIKey`.
- [ ] Register a TheyVoteForYou API key and add it to `EagleEye/Secrets.plist` as `TheyVoteForYouAPIKey`.

## Decide what Politica+ includes beyond other legislatures
- [ ] Decide which (if any) of the auto-dev2 features sit behind Politica+. Everything added on that branch is currently free. Candidates that cost nothing to run and feel premium: the on-device "Explain in Plain English" card, Your Scorecard + share image, and "your rep voted" notifications. Keeping stances and Contact Your Reps free is recommended — they're the civic core and the hook for the score. Whatever you choose, the paywall copy (`PoliticaPlusPaywallView.benefitList`) and the App Store description must name it, since App Review reads the paywall for the promises it makes.
- [ ] The switch is already built: `EagleEye/Services/Common/PremiumFeature.swift` lists the gateable features (plain-English explainer, Your Scorecard, Compare Members, Find a Member, Follow Topics), all set to `false` (free). Flip one to `true` and its entry point shows an "Unlock with Politica+" card that opens the paywall — verified in the simulator. `PremiumFeatureTests` then fails on purpose until the paywall's benefit list names the feature, since the paywall currently only promises other legislatures, state legislatures, the world map and election coverage.

## "Your Reps' Votes" widget
- [ ] Add an App Group (e.g. `group.Sawyer.EagleEye`) to both the Politica app and the PoliticaWidgetExtension in Signing & Capabilities. The widget can't read the app's saved delegation without it, and an entitlement change needs your Apple Developer account.

## Real-device checks for the auto-dev2 features
- [ ] On an Apple Intelligence-capable iPhone (iOS 26+), open a few bills and tap "Explain in Plain English". Confirm the explanations read accurately against the official summary, including one bill on a sensitive subject (it was verified in the simulator on S. 307).
- [ ] Place a call from the Contact Your Reps sheet (the simulator can't dial) and confirm the number connects to the right office.
- [ ] Leave the app backgrounded for a day with "Votes by your representatives" on and confirm an alert arrives after your House member votes.
- [ ] Add the Election Countdown widget to the Home Screen and the Lock Screen and check all four sizes.

## "Voting near you" card
- [ ] Register a Google Civic Information API key and add it to `EagleEye/Secrets.plist` as `GoogleCivicAPIKey`. It is free and needs no billing account: create a project at https://console.cloud.google.com, enable "Civic Information API" from the API Library, then make an API key under APIs & Services → Credentials and restrict it to that one API. 25,000 queries a day.
- [ ] Once the key is in, confirm the card actually fills for a few addresses. Coverage comes from the Voting Information Project, and some states do not publish early-voting sites until roughly four weeks out, so a state that is empty today may populate later — check a vote-by-mail state (Utah, Colorado) and an in-person one (Georgia, Texas) before deciding the feature is ready to ship. The card's query is place-level ("City, ST ZIP"), which has not yet been verified against the live API; if a state returns nothing for a place-level query but does return sites for a full street address, that is the thing to report back.
- [ ] Decide whether the Election Day footer link is enough. It currently uses whatever `votingLocationFinderUrl` the API returns for the state; if that comes back empty for some states, the fallback is a curated table of the 51 official lookup URLs (not built).

## Congress calendar for 2027
- [ ] Optional, each December: save the new House calendar PDF from https://www.majorityleader.gov (the "Full Calendar PDF" link) to Downloads and tell auto-dev. The recess card keeps working without it — the Senate side updates itself from senate.gov, and the House side falls back to house.gov's calendar — but the PDF gives exact session days and return dates further ahead. The site serves it as a file download, so an agent can't fetch it itself.

## App Store listing for the auto-dev2 release
- [ ] Review `docs/AppStoreListing.md` — a draft name/subtitle, promotional text, keywords, description, "What's New" and screenshot plan written against what the branch ships. Edit to taste and paste into App Store Connect. If you gate anything behind Politica+, move its line in the description under the Politica+ paragraph.

