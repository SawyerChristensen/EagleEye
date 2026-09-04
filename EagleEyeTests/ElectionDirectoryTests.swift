//
//  ElectionDirectoryTests.swift
//  EagleEyeTests
//
//  Structural guardrails for the hand-curated `ElectionDirectory` table.
//  Like `GovernorDirectoryTests`, this pins the shape — one array per
//  country keyed by a real `WorldBoundaries.json` id, non-empty fields,
//  chronologically ordered dates — so a bad edit after a cycle passes
//  fails loudly. It also exercises the 30-day "is an election going on"
//  window that drives the map's default-to-map-view behaviour. The
//  value-level "is this date still the statutory one" audit is the
//  separate `CuratedDirectoryFreshnessTests` staleness stamp.
//

import Testing
import Foundation
@testable import Politica

struct ElectionDirectoryTests {

    /// Every `CountryBoundary.id` bundled in `WorldBoundaries.json`.
    static let bundledCountryIDs: Set<String> = Set(
        CountryBoundaryLoader.loadCountries().map(\.id)
    )

    /// Flattened (key, election) pairs across the whole directory.
    static let allEntries: [(countryID: String, election: Election)] =
        ElectionDirectory.electionsByCountryID.flatMap { key, elections in
            elections.map { (key, $0) }
        }

    @Test func bundleExposesCountryIDsToResolveAgainst() {
        #expect(Self.bundledCountryIDs.count > 150)
    }

    @Test func everyKeyResolvesAgainstWorldBoundaries() {
        for key in ElectionDirectory.electionsByCountryID.keys {
            #expect(
                Self.bundledCountryIDs.contains(key),
                "ElectionDirectory key \(key) is not a country in WorldBoundaries.json"
            )
        }
    }

    @Test func everyCountryHasAtLeastOneElection() {
        for (key, elections) in ElectionDirectory.electionsByCountryID {
            #expect(!elections.isEmpty, "ElectionDirectory[\(key)] is an empty list")
        }
    }

    @Test func everyElectionCountryIDMatchesItsKey() {
        for (key, elections) in ElectionDirectory.electionsByCountryID {
            for election in elections {
                #expect(
                    election.countryID == key,
                    "election \"\(election.office)\" filed under \(key) but carries countryID \(election.countryID)"
                )
            }
        }
    }

    @Test func everyOfficeAndSummaryIsNonEmpty() {
        for entry in Self.allEntries {
            #expect(
                !entry.election.office.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "empty office for an election in \(entry.countryID)"
            )
            #expect(
                !entry.election.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "empty summary for \"\(entry.election.office)\" (\(entry.countryID))"
            )
        }
    }

    @Test func noDuplicateOfficePlusDateWithinACountry() {
        for (key, elections) in ElectionDirectory.electionsByCountryID {
            let signatures = elections.map { "\($0.office)@\($0.date.timeIntervalSince1970)" }
            #expect(
                Set(signatures).count == signatures.count,
                "duplicate office+date in ElectionDirectory[\(key)]"
            )
        }
    }

    /// Dates are built by force-unwrapping `Calendar.date(from:)`, so a
    /// malformed component would already crash on load; this just guards
    /// against a fat-fingered year landing decades off.
    @Test func everyDateIsWithinAPlausibleWindow() {
        let lowerBound = makeUTCDate(year: 2000, month: 1, day: 1)
        let upperBound = makeUTCDate(year: 2100, month: 1, day: 1)
        for entry in Self.allEntries {
            #expect(
                entry.election.date >= lowerBound && entry.election.date <= upperBound,
                "\(entry.countryID) election \"\(entry.election.office)\" has an implausible date \(entry.election.date)"
            )
        }
    }

    /// `ongoingElection` relies on each country's list being sorted
    /// oldest-first (its doc comment says so explicitly).
    @Test func eachCountrysElectionsAreChronologicallyOrdered() {
        for (key, elections) in ElectionDirectory.electionsByCountryID {
            let dates = elections.map(\.date)
            #expect(dates == dates.sorted(), "ElectionDirectory[\(key)] is not sorted oldest-first")
        }
    }

    // MARK: - Ongoing-window logic

    private static let day: TimeInterval = 24 * 60 * 60

    @Test func electionCountsAsOngoingOnItsOwnDate() {
        for (key, elections) in ElectionDirectory.electionsByCountryID {
            for election in elections {
                #expect(
                    ElectionDirectory.isElectionOngoing(forCountryID: key, on: election.date),
                    "\(key) \"\(election.office)\" is not flagged ongoing on its own date"
                )
            }
        }
    }

    @Test func electionCountsAsOngoingInsideThe30DayLead() {
        for (key, elections) in ElectionDirectory.electionsByCountryID {
            guard let first = elections.first else { continue }
            let insideWindow = first.date.addingTimeInterval(-15 * Self.day)
            #expect(
                ElectionDirectory.ongoingElection(forCountryID: key, on: insideWindow)?.id == first.id
            )
        }
    }

    @Test func electionIsNotOngoingTheDayAfterOrLongBefore() {
        for (key, elections) in ElectionDirectory.electionsByCountryID {
            guard let last = elections.last, let first = elections.first else { continue }
            let dayAfterLast = last.date.addingTimeInterval(Self.day)
            #expect(
                !ElectionDirectory.isElectionOngoing(forCountryID: key, on: dayAfterLast),
                "\(key) still flagged ongoing a day after its last scheduled election"
            )
            let longBeforeFirst = first.date.addingTimeInterval(-120 * Self.day)
            #expect(
                !ElectionDirectory.isElectionOngoing(forCountryID: key, on: longBeforeFirst),
                "\(key) flagged ongoing 120 days before its first scheduled election"
            )
        }
    }

    @Test func unknownCountryHasNoOngoingElection() {
        #expect(ElectionDirectory.ongoingElection(forCountryID: "ZZZ", on: Date()) == nil)
        #expect(ElectionDirectory.isElectionOngoing(forCountryID: "ZZZ", on: Date()) == false)
    }
}

/// A UTC-pinned date builder, mirroring `ElectionDirectory`'s own private
/// `makeUTCDate` so the plausible-window bounds match how the table's dates
/// are constructed.
private func makeUTCDate(year: Int, month: Int, day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar.date(from: DateComponents(year: year, month: month, day: day))!
}
