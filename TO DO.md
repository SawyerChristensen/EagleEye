# To Do

**Open tasks only.** Finished work lives in `docs/CompletedWork.md`; the detail for any
finished task is in its commit.

Conventions — keep this file short:
- One line per task, imperative. No completion essays: when you finish something, mark it
  `- [x]`, then move that line into `docs/CompletedWork.md` in the same commit and delete it
  from here. What you did and how goes in the commit message, not in this file.
- `- [ ]` todo · `- [~]` in progress, decomposed into indented subtasks · `- [-]` blocked
  (one short clause saying why).
- Long-form design notes belong in a `docs/` file, linked from the task line.

---

## Main Feed
- [~] Check the users current region and make that the free one. A US user should get the US congress for free. A swedish user should get the riksdag for free. All other legislative bodies that are outside of the users region should be gated behind a one time Politica+ purchase
  - [x] Add a region→free-legislature resolver (device `Locale.current.region`, mapped to `HomeFeedLegislature`, U.S. fallback) and gate the Home feed legislature switcher: picking any legislature other than the free one shows the Politica+ paywall unless unlocked
  - [ ] Apply the same region-based free/gated split to the Other Legislatures hub on the Your Reps tab — don't gate the home-region country, and gate the U.S. rows for non-U.S. regions
  - [ ] Reflect the region-based free legislature in the paywall copy / feature list and fix any README or docs still describing U.S. Congress as unconditionally free


## Map

- [~] Restore the state-level tier of the district map. Commit 8c48ff2 ("Map Performance
  Upgrades") deleted the district↔state crossfade along with the state-flag overlays, the
  governor pins and the state tap route, so today the map only has a district tier and a
  world tier. Consequences to fix together:
  - [x] Nothing ever assigns `DistrictMapView.selectedState`, so `StateDetailSheet` — which
    already renders the governor and pushes to `GovernorDetailView` — is unreachable dead
    code. Route taps to it above a `stateZoomThreshold`, the way `handleTap` already routes
    to countries above `worldOutlineZoomThreshold`.
  - [ ] Re-add governor pins at state zoom: `GovernorAnnotation` is commented out in
    `MapAnnotationViews.swift` and `rebuildAnnotations` still carries a
    "// Note: Governors loop removed." placeholder.
  - [ ] Decide what fills the state outlines at that zoom. The old per-state clipped-flag
    bitmaps are what made this slow; `MapFlagOverlay.swift`, `StateFlagZoomLayer.swift` and
    `StateFlagZoomController.swift` are design-outline-only sketches for a cheaper version.
    A flat party/neutral tint is an acceptable first slice — do not reintroduce per-state
    bitmap clipping without profiling it.
  - [ ] `README.md` currently claims "Zooming out fades district outlines into a state-level
    view." Correct it, or land the feature that makes it true.

## International expansion

- [~] Ship Politica for one more country at a time, each on its own branch, working down
  the ranking in `docs/InternationalExpansion.md` (UK / Canada / Ireland / Australia /
  Germany / Brazil / Netherlands / Sweden are done).
  - [ ] Pick the next country from `docs/InternationalExpansion.md`'s ranking and scaffold it
    on its own branch, following the seven countries already shipped.

## Standing (never checked off)

- [ ] Review the whole project for improvement opportunities and new feature ideas. This task is a permanent fixture at the bottom of the list, not a one-and-done item — it will only ever be reached once every other task above it is checked off or blocked, i.e. it's filler for otherwise-idle runs. Each time you pick it: look at the project from a fresh angle (code quality/tech debt, UX polish, missing features vs. competitors, accessibility, performance, monetization, localization gaps, App Store positioning — vary the angle across picks), then add 1-3 new concrete, actionable "- [ ]" tasks to the appropriate section(s) above based on what you find. After adding those, leave THIS line exactly as "- [ ]" — do NOT check it off — so it remains available to be picked again the next time the rest of the list is exhausted.
