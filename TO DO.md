# Politica — To Do

`[ ]` not started · `[~]` in progress · `[x]` done (delete when you like)
🤖 agent = open tasks in `TO DO_agent.md` · 👤 human = open tasks for you in `TO DO_human.md`
Auto-dev works top to bottom. It never starts anything in 💡 Ideas; move an item into a section above to queue it.
Older finished work is logged in `docs/CompletedWork.md`.

---

- [x] Unduplicate notifications
## 🎯 Data accuracy & test coverage
*Gate: no new countries until everything here is done. A country isn't done until every one of its official languages is fully translated.*
- [x] LegiScan API key
- [~] Germany & Australia API keys — 👤 human
- [x] API key audit + not-configured / failed / empty states
- [x] RepresentativesStore tests (ZIP → district → member)
- [x] Curated map directory tests + leader verification
- [x] Market performance snapshot verification + tests
- [x] LegiScan service tests + state spot-checks
- [x] LegislatureListStore tests

## 🌍 International expansion
- [x] UK, Canada, Ireland, Australia, Germany, Brazil, Netherlands, Sweden
- [x] Norway
- [x] France
- [x] Canadian French (fr-CA)
- [ ] Next country (after the data accuracy gate)

## ✨ Make it worth paying for (auto-dev2 branch)
- [x] Bill stances (Support / Oppose) + "Votes Your Way" alignment scores
- [x] Your Scorecard screen + shareable image
- [x] Contact Your Reps sheet with stance-aware call scripts
- [x] Home briefing strip (election countdown + how your reps voted)
- [x] On-device "Explain in Plain English" for bills (iOS 26+)
- [x] "Your rep voted" notifications + notification settings
- [x] Recent Record card, collapsible bill summaries
- [x] Election Countdown widget (Home + Lock Screen)
- [x] Take Politica+ out of 1.1: everything is free
- [ ] After 1.1: decide whether Politica+ comes back, and with what — 👤 human
- [~] "Your Reps' Votes" widget — 🤖 agent · 👤 human
- [~] Real-device checks for the auto-dev2 features — 👤 human
- [~] App Store listing for the auto-dev2 release — 👤 human
- [x] Localize the widget extension
- [x] Compare two members side by side
- [x] Bill History timeline (milestones + full action record)
- [x] Find a Member: search all of Congress by name, state or party
- [x] Bill sponsors, cosponsor party split, full-text + CBO links
- [x] Follow topics: "Following" feed filter + milestone alerts
- [x] What's New sheet
- [x] Weekly recap notification
- [x] Show when Congress is in recess
- [x] On the House floor this week (live from the Clerk's feed)
- [~] "Voting near you" card — needs a Google Civic API key — 👤 human
- [~] Congress calendar for 2027 — 🤖 agent · 👤 human
- [ ] Stances + scores for state legislators
- [x] Map: one tier at a time (districts + reps zoomed in, governor-tinted states + governor pins zoomed out), early-voting dots, 120 Hz prep
- [~] Real-device map check: smoothness at 120 Hz and the tier switch — 👤 human
- [x] Park the other-legislature surfaces for this release (hub row, globe menu, world map + leader pins) — code commented, not removed

## 🧹 Polish & tech debt
- [x] UI polish pass against the top civic apps (large titles, one card surface, smaller ringed portraits, party as data not chrome, brand accent) — see `docs/UIConventions.md`
- [ ] Restyle the parked Other Legislatures hub rows (`RepresentativeListRows.swift`, ten country rows) to the 56pt row convention before un-parking them
- [ ] Shared member detail view for all legislatures
- [ ] Shared bill detail view for all legislatures

## ♾️ Standing
- [~] Project review for new tasks — 🤖 agent

## 💡 Ideas
