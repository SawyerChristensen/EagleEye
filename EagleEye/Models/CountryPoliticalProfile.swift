//
//  CountryPoliticalProfile.swift
//  EagleEye
//
//  A country-level summary of how its political system works, shown when
//  tapping a country outline on the world map (see `CountryDetailSheet` in
//  `DistrictMapView.swift`). Every country's summary covers the same four
//  topics in the same order — government type, executive, legislature,
//  judiciary — so the sheet reads consistently no matter which country the
//  user taps, rather than being a freeform paragraph that varies in shape
//  from one country to the next.
//

import Foundation

/// A country's political-process summary, keyed to `CountryBoundary.id`.
struct CountryPoliticalProfile: Identifiable, Codable, Hashable {
    var id: String { countryID }
    /// ISO 3166-1 alpha-3 country code, matching `CountryBoundary.id`.
    let countryID: String
    /// e.g. "Federal presidential constitutional republic".
    let governmentType: String
    /// How the executive is chosen and what it does, e.g. "The president is
    /// directly elected to a four-year term and serves as both head of
    /// state and head of government."
    let executiveBranch: String
    /// The legislature's structure and how members are chosen, e.g. "A
    /// bicameral Congress: a 100-seat Senate and 435-seat House of
    /// Representatives, both directly elected."
    let legislativeBranch: String
    /// The judiciary's structure and how it's appointed, e.g. "An
    /// independent Supreme Court, whose justices are nominated by the
    /// president and confirmed by the Senate."
    let judicialBranch: String
}
