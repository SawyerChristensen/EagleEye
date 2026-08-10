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
