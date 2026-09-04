//
//  GovernorDirectoryTests.swift
//  EagleEyeTests
//
//  Structural guardrails for the hand-curated `GovernorDirectory` table:
//  the U.S. core it belongs to had zero tests while every foreign
//  legislature shipped with them. This pins the shape — one entry per
//  state, canonical codes, usable portrait URLs — so a bad edit after the
//  next election fails loudly. The value-level "is this the sitting
//  governor / does the portrait still 200" audit is a separate live pass.
//

import Testing
import Foundation
@testable import Politica

struct GovernorDirectoryTests {

    /// The 50 states, two-letter postal codes. No territories: the six
    /// non-voting jurisdictions have no state governor.
    static let canonicalStateCodes: Set<String> = [
        "AL", "AK", "AZ", "AR", "CA", "CO", "CT", "DE", "FL", "GA",
        "HI", "ID", "IL", "IN", "IA", "KS", "KY", "LA", "ME", "MD",
        "MA", "MI", "MN", "MS", "MO", "MT", "NE", "NV", "NH", "NJ",
        "NM", "NY", "NC", "ND", "OH", "OK", "OR", "PA", "RI", "SC",
        "SD", "TN", "TX", "UT", "VT", "VA", "WA", "WV", "WI", "WY",
    ]

    @Test func hasExactlyFiftyEntries() {
        #expect(GovernorDirectory.all.count == 50)
    }

    @Test func stateCodesAreUniqueAndCoverAllFiftyStates() {
        let codes = GovernorDirectory.all.map(\.state)
        #expect(Set(codes).count == codes.count, "duplicate state code in GovernorDirectory")
        #expect(Set(codes) == Self.canonicalStateCodes, "state codes do not match the canonical 50")
    }

    @Test func everyNameIsNonEmpty() {
        for governor in GovernorDirectory.all {
            #expect(
                !governor.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "empty governor name for \(governor.state)"
            )
        }
    }

    @Test func everyPortraitURLIsPresentParseableAndNGAHosted() {
        for governor in GovernorDirectory.all {
            guard let url = governor.portraitURL else {
                Issue.record("missing portrait URL for \(governor.state) (\(governor.name))")
                continue
            }
            #expect(url.scheme == "https", "\(governor.state) portrait URL is not https: \(url)")
            let host = url.host() ?? ""
            #expect(
                host == "nga.org" || host.hasSuffix(".nga.org"),
                "\(governor.state) portrait URL is not NGA-hosted: \(url)"
            )
            #expect(!(url.lastPathComponent.isEmpty), "\(governor.state) portrait URL has no file component: \(url)")
        }
    }

    @Test func lookupByStateCodeIsCaseInsensitive() {
        for governor in GovernorDirectory.all {
            #expect(GovernorDirectory.governor(forState: governor.state)?.id == governor.id)
            #expect(GovernorDirectory.governor(forState: governor.state.lowercased())?.id == governor.id)
        }
        #expect(GovernorDirectory.governor(forState: "ZZ") == nil)
    }
}
