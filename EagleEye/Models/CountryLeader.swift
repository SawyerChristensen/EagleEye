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
    ///
    /// Curated English `String`, not a `LocalizedStringKey`. It reaches the user
    /// localized only through `localizedTitle` — the render sites are
    /// `CountryDetailSheet`'s `countryDetail.leaderSubheading` and the leader
    /// pin's callout/VoiceOver label in `Views/Map/MapAnnotationViews.swift`.
    /// Any new title value added to `CountryLeaderDirectory` must also be added
    /// as a key to `Localizable.xcstrings` with `es` + `de` translations, or it
    /// will render verbatim English in those locales.
    let title: String

    /// `title` resolved through the String Catalog so `es`/`de` builds show a
    /// translated office name; falls back to the raw English string for any
    /// value not yet keyed in `Localizable.xcstrings`.
    var localizedTitle: String {
        String(
            localized: String.LocalizationValue(title),
            comment: "A country leader's office/title (e.g. “President”, “Prime Minister”), shown on the world-map country detail sheet and leader pin."
        )
    }
}
