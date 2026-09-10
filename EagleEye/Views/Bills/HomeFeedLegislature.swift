//
//  HomeFeedLegislature.swift
//  EagleEye
//
//  The national legislature whose recent-bill feed the Home tab is showing.
//  Picked from the globe menu in `HomeFeedView`'s top-left toolbar slot and
//  persisted across launches. `.unitedStates` is the built-in `HomeFeedView`
//  list of bills in Congress; every other case defers to that country's
//  existing `*BillsFeedView` — the same screens reached from the Other
//  Legislatures hub on the "Your Reps" tab.
//

import SwiftUI

enum HomeFeedLegislature: String, CaseIterable, Identifiable {
    case unitedStates
    case unitedKingdom
    case canada
    case ireland
    case australia
    case germany
    case brazil
    case netherlands
    case sweden
    case norway
    case france

    var id: String { rawValue }

    /// Row label in the globe menu — the legislature's own name, matching the
    /// Other Legislatures hub's section subheaders.
    var menuTitle: String {
        switch self {
        case .unitedStates: "U.S. Congress"
        case .unitedKingdom: "UK Parliament"
        case .canada: "Parliament of Canada"
        case .ireland: "Oireachtas Éireann"
        case .australia: "Parliament of Australia"
        case .germany: "Deutscher Bundestag"
        case .brazil: "Câmara dos Deputados"
        case .netherlands: "Tweede Kamer"
        case .sweden: "Riksdag"
        case .norway: "Storting"
        case .france: "Assemblée nationale"
        }
    }

    /// Natural Earth alpha-3 id, for `CountryFlagDirectory.flagEmoji`.
    private var countryID: String {
        switch self {
        case .unitedStates: "USA"
        case .unitedKingdom: "GBR"
        case .canada: "CAN"
        case .ireland: "IRL"
        case .australia: "AUS"
        case .germany: "DEU"
        case .brazil: "BRA"
        case .netherlands: "NLD"
        case .sweden: "SWE"
        case .norway: "NOR"
        case .france: "FRA"
        }
    }

    /// The legislature's flag emoji, shown next to `menuTitle`.
    var flag: String {
        CountryFlagDirectory.flagEmoji(forCountryID: countryID) ?? "🏛️"
    }

    /// The one legislature whose feed a user in this device's region reads for
    /// free; every other legislature's feed is gated behind Politica+. Keyed to
    /// `Locale.current.region` (the Settings › General › Language & Region
    /// choice, no location permission needed), and falls back to the U.S.
    /// Congress when the region isn't one Politica has shipped so the majority
    /// of users still land on a free feed.
    static var freeForCurrentRegion: HomeFeedLegislature {
        freeLegislature(forRegion: Locale.current.region?.identifier)
    }

    /// Region-identifier → free legislature mapping, split out from
    /// `freeForCurrentRegion` so it can be exercised without stubbing
    /// `Locale.current`.
    static func freeLegislature(forRegion regionIdentifier: String?) -> HomeFeedLegislature {
        switch regionIdentifier {
        case "US": .unitedStates
        case "SE": .sweden
        case "GB": .unitedKingdom
        case "CA": .canada
        case "IE": .ireland
        case "AU": .australia
        case "DE": .germany
        case "BR": .brazil
        case "NL": .netherlands
        case "NO": .norway
        case "FR": .france
        default: .unitedStates
        }
    }
}
