//
//  ElectionDirectory.swift
//  EagleEye
//
//  Curated schedule of upcoming elections, keyed by country (ISO 3166-1
//  alpha-3, matching `CountryBoundary.id`), used to detect whether an
//  election is currently going on so the app can default to the map view
//  and surface election details (see the "Detect if an election is going
//  on" to-do). Mirrors `CountryLeaderDirectory`/`CountryPoliticalProfileDirectory`'s
//  bundled-lookup pattern.
//
//  Starts with the United States only: its federal election calendar is
//  fixed by law (Article I / the 20th Amendment set the day; midterms and
//  presidential elections both fall on "the Tuesday after the first Monday
//  in November" of every even year), so these dates are stable years in
//  advance. Other countries are deliberately left out for now — many call
//  elections on short notice (snap elections, no-confidence votes,
//  postponements), so a hand-curated date for them would go stale far
//  faster than this file is likely to be revisited; adding them is a
//  follow-up once there's a plan to keep them current.
//

import Foundation

enum ElectionDirectory {
    /// When the schedule below was last checked against the statutory U.S.
    /// federal election calendar (Article I / the 20th Amendment). These
    /// dates are fixed years in advance, but `CuratedDirectoryFreshnessTests`
    /// fails once this is more than six months stale so a lapsed cycle (e.g.
    /// the 2026 midterm passing without the next one being added) gets caught.
    static let lastVerified = makeUTCDate(year: 2026, month: 9, day: 4)

    /// Scheduled elections, keyed by country ID. Each country may have
    /// more than one election on the books (e.g. a midterm and the
    /// following presidential election).
    static let electionsByCountryID: [String: [Election]] = [
        "USA": [
            Election(
                countryID: "USA",
                office: "U.S. Midterm General Election",
                date: makeUTCDate(year: 2026, month: 11, day: 3),
                summary: "All 435 U.S. House seats and roughly a third of the Senate are up for election, along with many state and local races."
            ),
            Election(
                countryID: "USA",
                office: "U.S. Presidential General Election",
                date: makeUTCDate(year: 2028, month: 11, day: 7),
                summary: "The President and Vice President are up for election, alongside the full U.S. House, roughly a third of the Senate, and many state and local races."
            ),
        ],
    ]

    /// How many days before an election's date it counts as "ongoing" —
    /// meant to loosely cover the early-voting window most U.S. states
    /// offer, rather than only the single day of the vote itself.
    private static let ongoingWindow: TimeInterval = 30 * 24 * 60 * 60

    /// The election counted as currently ongoing for the given country as
    /// of `date`, if any (the nearest one whose ongoing window contains
    /// `date`, since a country's list stays sorted chronologically here).
    static func ongoingElection(forCountryID countryID: String, on date: Date = Date()) -> Election? {
        guard let elections = electionsByCountryID[countryID] else { return nil }
        return elections.first { election in
            let windowStart = election.date.addingTimeInterval(-ongoingWindow)
            return date >= windowStart && date <= election.date
        }
    }

    /// Whether any election counts as currently ongoing for the given
    /// country as of `date`.
    static func isElectionOngoing(forCountryID countryID: String, on date: Date = Date()) -> Bool {
        ongoingElection(forCountryID: countryID, on: date) != nil
    }

    /// The soonest election on or after `date` for the given country, for a
    /// countdown. Compared by calendar day in UTC (how the dates above are
    /// stored), so election day itself still counts as upcoming all day.
    static func nextElection(forCountryID countryID: String, on date: Date = Date()) -> Election? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let today = calendar.startOfDay(for: date)
        return electionsByCountryID[countryID]?
            .filter { $0.date >= today }
            .min { $0.date < $1.date }
    }

    /// Whole days from `date` until the election's day, 0 on the day itself.
    static func daysUntil(_ election: Election, from date: Date = Date()) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.startOfDay(for: date)
        let end = calendar.startOfDay(for: election.date)
        return max(0, calendar.dateComponents([.day], from: start, to: end).day ?? 0)
    }

    private static func makeUTCDate(year: Int, month: Int, day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components)!
    }
}
