//
//  GovernorFunderDirectory.swift
//  EagleEye
//
//  Top PAC and individual funders for the "money" section of a governor's
//  profile, mirroring `RepresentativeDetailView`'s funders sections. Unlike
//  representatives and senators, governors run in state races the FEC
//  doesn't track, and there's no free, uniform live data source across all
//  50 states' campaign-finance disclosures the way OpenFEC covers federal
//  candidates.
//
//  Researched (2026) and re-confirmed dead ends, in case a future pass wants
//  to revisit this:
//    - OpenSecrets' API — which would have been the obvious pick, since it's
//      the standard aggregator for this kind of data — was discontinued
//      entirely on 2025-04-15; api.opensecrets.org no longer serves requests
//      and the org points integrators at a paid "commercial data" contact
//      instead.
//    - The National Institute on Money in Politics' FollowTheMoney.org, which
//      used to be the free standardized source for all-50-states
//      campaign-finance data, has folded into OpenSecrets and says outright
//      its site "isn't maintained" during that integration. Its only
//      remaining API call is `entity.php?eid=...`, which requires already
//      knowing a candidate's internal Entity ID — there's no documented
//      search-by-name-and-office endpoint to resolve a sitting governor to
//      one, and its underlying data is frozen at the 2024 election cycle, so
//      it can't track a governor's fundraising going forward regardless.
//    - Each state runs its own campaign-finance disclosure system (some
//      offer CSV exports, a handful have bespoke APIs), but there's no
//      uniform schema across them the way LegiScan normalizes bill data (see
//      `LegiScanService`) — building and maintaining 50 one-off scrapers is
//      out of scope for what this section needs.
//
//  Left empty intentionally: earlier versions seeded this with hand-curated
//  real figures for a handful of states, but that made those states' funder
//  sections look like they were backed by a live source when they weren't,
//  while every other state correctly showed nothing. Every state now shows
//  the same empty state until a real API is wired up here.
//

import Foundation

enum GovernorFunderDirectory {
    /// Top PAC contributors, keyed by the governor's two-letter postal code.
    /// Empty until a live source is wired up — see the file comment above.
    static let pacFunders: [GovernorFunder] = []

    /// Top individual contributors (totaled by employer or occupation),
    /// keyed by the governor's two-letter postal code. Empty until a live
    /// source is wired up — see the file comment above.
    static let individualFunders: [GovernorFunder] = []

    /// The PAC funders on record for the given state.
    static func pacFunders(forState state: String) -> [Funder] {
        pacFunders
            .filter { $0.state.caseInsensitiveCompare(state) == .orderedSame }
            .map(\.funder)
    }

    /// The individual funders on record for the given state.
    static func individualFunders(forState state: String) -> [Funder] {
        individualFunders
            .filter { $0.state.caseInsensitiveCompare(state) == .orderedSame }
            .map(\.funder)
    }
}
