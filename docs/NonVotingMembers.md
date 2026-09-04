# The six non-voting House members

**Decision (2026-09-04): the app seats them.** Washington, D.C., Puerto Rico, and
the four permanently-inhabited territories — Guam, the U.S. Virgin Islands,
American Samoa, and the Northern Mariana Islands — each send one member to the
U.S. House: five *Delegates* and, for Puerto Rico, a *Resident Commissioner*.
They are sworn in, sit on and vote in committee, and sponsor legislation, but
under House rules they cannot vote on final passage on the floor.

They are the only House representation their ~4 million constituents have, so the
app shows them rather than excluding them. What was missing was anything that
*pinned that down* or let the UI say "non-voting" — this note and
`NonVotingMemberTests` close that gap.

## How they flow through the app

| Seam | Behaviour |
| --- | --- |
| `Congress.gov /member` roster | Returns a delegate exactly like an at-large House member: chamber `"House of Representatives"`, **no district number**. |
| `Representative.init(member:)` | Maps to `office == .representative`, `district == nil`. (The bundled test fixture `congress-gov-members-roster.json` encodes the seat as `district: 0`; the mapping tolerates both.) |
| `Representative.isNonVotingDelegate` | `true` when `office == .representative` and `state` is one of the six jurisdictions (matched by two-letter code *or* full name). |
| `Representative.officeTitle` / `subtitle` / `roleDescription` | Read "Delegate" (or "Resident Commissioner" for PR) instead of "Rep.", and drop the district suffix. |
| `RepresentativesStore.delegation(from:district:)` | Seats the delegate as the user's sole House member. No numbered district resolves for the seat (the Census geocoder returns the unnumbered delegate district for D.C./PR and nothing for the four territories), so the **lowest-district fallback** is what catches them. Territories have no senators, so the delegation is just `[delegate]`. |
| District map | Only D.C. and Puerto Rico have a bundled boundary, drawn as district `0`; `DistrictMapView.districtKey` normalises the delegate's state to `DC` / `PR` so the tap resolves the delegate. The four territories are deliberately absent from the district map. |

## What the tests assert

`EagleEyeTests/NonVotingMemberTests.swift`:

- A `/member` page of all six delegates (live shape, no `district` key) decodes to
  six seated `.representative` rows, each `district == nil` and
  `isNonVotingDelegate == true`.
- The `district: 0` fixture shape is still recognised as a delegate.
- An at-large *state* representative (WY, SD, AK) and ordinary members / senators
  are **not** flagged.
- `subtitle` / `roleDescription` name the seat ("Delegate", "Resident
  Commissioner").
- The bundled `congress-gov-members-roster.json` fixture contains exactly six
  `isNonVotingDelegate` rows, for exactly the six jurisdictions, none with a
  numbered district.
- `Representative.nonVotingDelegateJurisdictionCodes` matches the six-jurisdiction
  set already pinned by `CongressRosterAuditTests`.
- `RepresentativesStore.delegation(from:district:)` seats a lone delegate whether
  the district is unknown (`nil`) or the geocoder returned the unnumbered
  delegate-district value, and leaves an ordinary state delegation unchanged.
