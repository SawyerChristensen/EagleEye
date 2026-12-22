# App Store Listing — Draft

A working draft for App Store Connect, written against what the `auto-dev2` branch
actually ships. Nothing here has been submitted. Every claim below maps to a feature
in the app; if a feature is cut, edit the matching line before using this.

Character limits: name 30 · subtitle 30 · promotional text 170 · keywords 100 ·
description 4,000 · what's new 4,000.

---

## Name
`Politica: Track Your Congress` (29)

## Subtitle — pick one
- `See if your reps vote your way` (30)
- `Your reps, their votes, scored` (30)

## Promotional text (170; editable without a new build)
> Congress is back in session soon. See what's headed to a vote this week, mark where
> you stand, and find out how often your own representatives vote your way.

Rotate this with the calendar. It is the one field that can follow the news:
recess ending, an election countdown, a big vote week.

## Keywords (100, comma-separated, no spaces, don't repeat words from the name)
`representatives,senator,bills,vote,voting record,legislation,civic,election,government,politics,law`

## Description

**Know who represents you — and whether they represent you.**

Politica finds your senators, your House member, and your governor from your location
or ZIP code, then shows you what they're actually doing: every recent vote, the bills
they wrote, who funds them, and the stocks they trade.

**Do your reps vote your way?**
Mark any bill Support or Oppose. Politica compares your stances with how each of
your representatives voted on final passage of the same bills and gives each one a
score. See your whole delegation side by side on Your Scorecard, and share it.

**Before the vote, not after.**
See what's scheduled on the House floor this week, straight from the House Clerk.
Get notified when a bill you're following is headed to a vote. Then call: every bill
comes with your representatives' office numbers and a short script that reflects
your position.

**Bills you can actually read.**
A ranked feed of what's moving in Congress. Each bill has its official summary, a
milestone timeline, its sponsor and cosponsors by party, links to the full text and
the CBO cost estimate, and the complete roll call with your own representatives on
top. On supported devices, one tap restates the summary in plain English — generated
on your phone, never sent anywhere.

**Follow what matters to you.**
Pick from 32 policy areas. Filter the feed to your topics and get an alert when one
of their bills passes a chamber or becomes law.

**The whole picture.**
- Search every member of Congress by name, state, or party
- Compare two of your members: how often they vote together, and where they split
- An interactive map of every congressional district, with demographics
- Know when Congress is in recess and when it's back
- Election countdown, weekly recap, and alerts when your representatives vote
- Home Screen and Lock Screen widgets

**Private by design.**
No account. No analytics. Your stances and the topics you follow never leave your
device, and your location is used only to find your representatives.

**Free.**
Everything in the app is included. No purchases, no subscription, no ads.

Available in English, Spanish, German, French, Canadian French, Brazilian Portuguese,
Dutch, Swedish, and Norwegian.

*Politica is independent and nonpartisan. It is not affiliated with any government
body, party, or campaign. Data comes from official public sources including
Congress.gov, senate.gov, the House Clerk, the FEC, and the Census Bureau,
as well as from LegiScan.*

## What's New (1.1, as set in App Store Connect on 2026-12-21)

Written against everything since 1.0 (build 3, released 2026-07-21), leaving out the
parked features (Politica+, state legislatures, other countries). Plain text: App Store
Connect doesn't render bold. The es-MX localization carries a Spanish version that uses
the app's own Spanish labels; edit both if a line changes.

```
Do your reps vote your way? Mark any bill Support or Oppose, and Politica scores each of your representatives on how often they vote the way you would. See your whole delegation on Your Scorecard, and share it.

Ready for the new Congress: when it's sworn in on January 3, Politica switches to the new members and district lines on its own, and each new governor appears on their swearing-in day.

Also new:
• On the House floor this week: see what's coming to a vote, and get an alert when a bill you follow is scheduled
• Contact Your Reps: office numbers and a ready-to-read call script on every bill
• Every bill's sponsors and cosponsors by party, a milestone timeline, and links to the full text and the CBO cost estimate
• Explain in Plain English: a bill's summary restated simply, generated on your iPhone (on supported devices)
• Follow any of 32 topics, filter the feed to them, and get an alert when their bills pass
• Alerts when your representatives vote, plus a weekly recap of what Congress did
• Find any member of Congress by name, state, or party, and compare two of yours side by side
• Know when Congress is in recess and when it's back
• Search bills, keep your saved bills in one list, and share any bill or member
• A clearer map: zoom out to see each state's governor
• New widgets, including for the Lock Screen and StandBy
• Better with VoiceOver, larger text, and on iPad
• Now in German, French, Brazilian Portuguese, Dutch, Swedish, and Norwegian

Fixed: the wrong House member showing in some districts, House votes after mid-September missing from voting records, new-law alerts arriving twice, and a blank screen on launch.
```

## Product page header and search results images

Both show the embossed Capitol beside "Politica" on the brand gradient, drawn by
`tools/appstore-art/make_search_header.swift` (`--header` for the header; `--guides`
outlines Apple's safe area, don't upload that version).

- [`AppStoreProductPageHeader.png`](AppStoreProductPageHeader.png): 3840×1646 (21:9), the
  `PRODUCT_PAGE_HEADER_ASSET` at the top of the listing. Placed on 1.1 en-US through the
  App Store Connect API on 2026-12-21.
- [`AppStoreSearchHeader.png`](AppStoreSearchHeader.png): 3840×2560 (3:2), for the
  `APP_STORE_SEARCH_RESULTS_ASSET`. It's in the asset library but not placed on 1.1: it was
  placed by mistake, and by the time the header went in, that placement no longer existed.

English (en-US) only; es-MX has no placements of its own. A changed image means a new asset
library upload and a new placement, since placements can't be edited.

## Screenshot plan (6.9" iPhone; order matters — the first three show in search)

1. **Your Scorecard** with three scored members — caption: *"Do your reps vote your way?"*
2. **Bill screen** scrolled to the stance card + "Contact Your Reps" — *"Take a stand. Then make the call."*
3. **Home feed** with the briefing card (floor schedule, election countdown, recess) — *"What's happening in Congress, right now."*
4. **On the House Floor** list — *"See it before the vote."*
5. **Bill screen** scrolled to Sponsors + History — *"The full story of every bill."*
6. **Compare Members** with a "Voting Together" split — *"Where your senators split."*
7. **District map** — *"Every district. Every representative."*
8. **Plain-English explainer** expanded — *"Legalese, translated. On your device."*

Use a delegation with mixed scores (a green, an orange, and a red ring read better
than three identical ones), and take shots 3–4 during a week the House is in session
so the floor schedule is populated.

## App Review notes (things a reviewer will check)

- **Location:** used only to find the user's congressional district; resolved
  on-device; ZIP entry works with location denied.
- **Notifications:** all local, created on-device during background refresh; each
  category has its own switch in Settings › Notifications.
- **Purchases:** none. This release sells nothing and locks nothing, so don't attach
  an in-app purchase to the version in App Store Connect.
- **On-device AI:** "Explain in Plain English" uses Apple's on-device model
  (iOS 26+, Apple Intelligence devices only); it restates the official summary,
  is labeled as generated, and is hidden where the model is unavailable.
- **Not a government app:** the description and Settings both say so; data sources
  are credited in Settings › Data Sources & Attributions.
