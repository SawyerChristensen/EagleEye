//
//  CountryLeader.swift
//  EagleEye
//
//  A country's current head of state or head of government, shown as the
//  world map's per-country leader annotation (see `CountryLeaderDirectory`).
//  Countries with both a head of state and a separate head of government
//  (most parliamentary systems) list whichever office holds the operative
//  political leadership — a ceremonial monarch or president is skipped in
//  favor of the prime minister/chancellor actually running the government,
//  and vice versa for absolute monarchies where the monarch IS the
//  executive.
//

import Foundation

/// The current leader of a country, keyed to its `CountryBoundary.id`.
struct CountryLeader: Identifiable, Codable, Hashable {
    var id: String { countryID }
    /// ISO 3166-1 alpha-3 country code, matching `CountryBoundary.id`.
    let countryID: String
    let name: String
    /// e.g. "President", "Prime Minister", "King", "Chancellor", "Emir".
    let title: String
}
