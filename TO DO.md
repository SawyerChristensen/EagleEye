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

## International expansion

- [~] Ship Politica for one more country at a time, each on its own branch, working down
  the ranking in `docs/InternationalExpansion.md` (UK / Canada / Ireland / Australia /
  Germany / Brazil / Netherlands / Sweden are done).
  - [ ] Pick the next country from `docs/InternationalExpansion.md`'s ranking and scaffold it
    on its own branch, following the seven countries already shipped.

## Standing (never checked off)

- [ ] Review the whole project for improvement opportunities and new feature ideas. This task is a permanent fixture at the bottom of the list, not a one-and-done item — it will only ever be reached once every other task above it is checked off or blocked, i.e. it's filler for otherwise-idle runs. Each time you pick it: look at the project from a fresh angle (code quality/tech debt, UX polish, missing features vs. competitors, accessibility, performance, monetization, localization gaps, App Store positioning — vary the angle across picks), then add 1-3 new concrete, actionable "- [ ]" tasks to the appropriate section(s) above based on what you find. After adding those, leave THIS line exactly as "- [ ]" — do NOT check it off — so it remains available to be picked again the next time the rest of the list is exhausted.
