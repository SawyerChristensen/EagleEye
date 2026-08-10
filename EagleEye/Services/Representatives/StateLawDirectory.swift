//
//  StateLawDirectory.swift
//  EagleEye
//
//  Notable bills each governor has signed into law, shown on their profile's
//  "Laws Passed" section. As with `GovernorDirectory`, there's no free API
//  that tracks state legislation the way Congress.gov does for federal bills
//  (LegiScan and Open States both require a paid or registered API key for
//  the volume this app would need).
//
//  Left empty intentionally: earlier versions seeded this with hand-curated
//  real laws for a handful of states, but that made those states' "Laws
//  Passed" section look like it was backed by a live source when it wasn't,
//  while every other state correctly showed nothing. Every state now shows
//  the same empty state until a real API is wired up here.
//

import Foundation

enum StateLawDirectory {
    /// Notable signed bills, keyed by the governor's two-letter postal code.
    /// Ordered newest first within each state. Empty until a live source is
    /// wired up — see the file comment above.
    static let all: [StateLaw] = []

    /// The signed laws on record for the given state, matched by two-letter
    /// postal code and sorted most recent first.
    static func laws(forState state: String) -> [StateLaw] {
        all
            .filter { $0.state.caseInsensitiveCompare(state) == .orderedSame }
            .sorted { $0.dateSigned > $1.dateSigned }
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day)) ?? .now
    }
}
