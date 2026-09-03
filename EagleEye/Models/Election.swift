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
    ///
    /// Curated English `String`, not a `LocalizedStringKey`. It reaches the user
    /// localized only through `localizedOffice` — the render sites are
    /// `ElectionBanner` and `ElectionDetailSheet` in
    /// `Views/Map/DistrictMapSheets.swift`. Any new office value added to
    /// `ElectionDirectory` must also be added as a key to `Localizable.xcstrings`
    /// with `es` + `de` translations, or it will render verbatim English there.
    let office: String
    /// The election/voting day itself.
    let date: Date
    /// A short human-readable description of what's being decided, e.g.
    /// "All 435 House seats and roughly a third of the Senate are up for
    /// election, along with numerous state and local races."
    let summary: String

    /// `office` resolved through the String Catalog so `es`/`de` builds show a
    /// translated election name; falls back to the raw English string for any
    /// value not yet keyed in `Localizable.xcstrings`.
    var localizedOffice: String {
        String(
            localized: String.LocalizationValue(office),
            comment: "An election's name/office (e.g. “U.S. Midterm General Election”), shown in the map election banner and detail sheet."
        )
    }
}
