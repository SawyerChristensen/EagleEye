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

    /// Governors-elect are exempt: the NGA publishes a portrait once they're in
    /// office. Moving one into `seated` is when it has to be added.
    @Test func everySeatedPortraitURLIsPresentParseableAndNGAHosted() {
        for governor in GovernorDirectory.seated {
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

    // MARK: - Handovers

    private func eastern(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 18) -> Date {
        CongressCalendarDirectory.easternCalendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour)
        )!
    }

    @Test func eachGovernorElectTakesOverOnTheDayTheyAreSwornIn() throws {
        for incoming in GovernorDirectory.incoming {
            let day = try #require(incoming.tookOffice, "\(incoming.state) has no swearing-in date")
            let before = GovernorDirectory.governor(forState: incoming.state, on: day.addingTimeInterval(-86_400))
            #expect(before?.name != incoming.name, "\(incoming.name) is shown too early")
            #expect(GovernorDirectory.governor(forState: incoming.state, on: day)?.id == incoming.id)
        }
    }

    @Test func theRosterStaysFiftyStatesThroughoutTheHandovers() {
        for day in 1...31 {
            let states = GovernorDirectory.governors(on: eastern(2027, 1, day)).map(\.state)
            #expect(states.count == 50 && Set(states) == Self.canonicalStateCodes, "Jan \(day)")
        }
    }

    /// Spot checks against the results: Alaska changed hands in December, Texas
    /// is the last of January's, and the parties add up to the 30–20 split the
    /// 2026 elections produced.
    @Test func theMidtermResultsAreReflected() {
        #expect(GovernorDirectory.governor(forState: "AK", on: eastern(2026, 12, 20))?.name == "Jonathan Kreiss-Tomkins")
        #expect(GovernorDirectory.governor(forState: "TX", on: eastern(2027, 1, 18))?.name == "Greg Abbott")
        #expect(GovernorDirectory.governor(forState: "TX", on: eastern(2027, 1, 19))?.name == "Gina Hinojosa")
        let settled = GovernorDirectory.governors(on: eastern(2027, 2, 1))
        #expect(settled.filter { $0.party == .democrat }.count == 30)
        #expect(settled.filter { $0.party == .republican }.count == 20)
    }
}
