//
//  Election.swift
//  EagleEye
//
//  A single scheduled election, used to detect "is an election going on
//  right now" (see `ElectionDirectory`) so the app can default to the map
//  view and surface election information during that window.
//

import Foundation

/// A scheduled election, keyed to a country via `countryID`.
struct Election: Identifiable, Codable, Hashable {
    var id: String { "\(countryID)-\(office)-\(Int(date.timeIntervalSince1970))" }
    /// ISO 3166-1 alpha-3 country code, matching `CountryBoundary.id`.
    let countryID: String
    /// e.g. "U.S. Midterm General Election".
    let office: String
    /// The election/voting day itself.
    let date: Date
    /// A short human-readable description of what's being decided, e.g.
    /// "All 435 House seats and roughly a third of the Senate are up for
    /// election, along with numerous state and local races."
    let summary: String
}
