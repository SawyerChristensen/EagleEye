//
//  CountryFlagDirectory.swift
//  EagleEye
//
//  Country flags for the world map's country-outline overlay (see
//  `DistrictMapView`'s `.countryOutline` role). Unlike `StateFlagDirectory`,
//  which ships 52 curated PNGs, bundling individual flag images for all ~177
//  countries in `WorldBoundaries.json` isn't practical here, so flags are
//  rendered on the fly from each country's Unicode regional-indicator flag
//  emoji instead — no assets, no network, works for nearly every bundled
//  country.
//

import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum CountryFlagDirectory {
    /// When the ISO 3166-1 alpha-2 map below was last checked against
    /// `WorldBoundaries.json`'s country set and the ISO 3166-1 standard.
    /// These codes effectively never change, but `CuratedDirectoryFreshnessTests`
    /// fails once this is more than six months stale so the mapping still gets
    /// a periodic glance (e.g. after a `WorldBoundaries.json` refresh).
    static let lastVerified = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 4)) ?? .distantPast

    /// ISO 3166-1 alpha-2 code for each bundled country, keyed by
    /// `CountryBoundary.id` (Natural Earth's ISO 3166-1 alpha-3 id). A
    /// handful of disputed/unrecognized territories Natural Earth includes
    /// have no standard alpha-2 code (Antarctica `ATA`, Northern Cyprus
    /// `CYN`, Somaliland `SOL`) and are simply absent — `flagEmoji`/
    /// `flagImage` return `nil` for them rather than guessing.
    ///
    /// Not `private`: `CountryFlagDirectoryTests` walks this map to check
    /// every key resolves against `WorldBoundaries.json` and every value is
    /// a well-formed, unique alpha-2 code.
    static let iso2ByCountryID: [String: String] = [
        "AFG": "AF",
        "AGO": "AO",
        "ALB": "AL",
        "ARE": "AE",
        "ARG": "AR",
        "ARM": "AM",
        "ATF": "TF",
        "AUS": "AU",
        "AUT": "AT",
        "AZE": "AZ",
        "BDI": "BI",
        "BEL": "BE",
        "BEN": "BJ",
        "BFA": "BF",
        "BGD": "BD",
        "BGR": "BG",
        "BHS": "BS",
        "BIH": "BA",
        "BLR": "BY",
        "BLZ": "BZ",
        "BOL": "BO",
        "BRA": "BR",
        "BRN": "BN",
        "BTN": "BT",
        "BWA": "BW",
        "CAF": "CF",
        "CAN": "CA",
        "CHE": "CH",
        "CHL": "CL",
        "CHN": "CN",
        "CIV": "CI",
        "CMR": "CM",
        "COD": "CD",
        "COG": "CG",
        "COL": "CO",
        "CRI": "CR",
        "CUB": "CU",
        "CYP": "CY",
        "CZE": "CZ",
        "DEU": "DE",
        "DJI": "DJ",
        "DNK": "DK",
        "DOM": "DO",
        "DZA": "DZ",
        "ECU": "EC",
        "EGY": "EG",
        "ERI": "ER",
        "ESP": "ES",
        "EST": "EE",
        "ETH": "ET",
        "FIN": "FI",
        "FJI": "FJ",
        "FLK": "FK",
        "FRA": "FR",
        "GAB": "GA",
        "GBR": "GB",
        "GEO": "GE",
        "GHA": "GH",
        "GIN": "GN",
        "GMB": "GM",
        "GNB": "GW",
        "GNQ": "GQ",
        "GRC": "GR",
        "GRL": "GL",
        "GTM": "GT",
        "GUY": "GY",
        "HND": "HN",
        "HRV": "HR",
        "HTI": "HT",
        "HUN": "HU",
        "IDN": "ID",
        "IND": "IN",
        "IRL": "IE",
        "IRN": "IR",
        "IRQ": "IQ",
        "ISL": "IS",
        "ISR": "IL",
        "ITA": "IT",
        "JAM": "JM",
        "JOR": "JO",
        "JPN": "JP",
        "KAZ": "KZ",
        "KEN": "KE",
        "KGZ": "KG",
        "KHM": "KH",
        "KOR": "KR",
        "KOS": "XK",
        "KWT": "KW",
        "LAO": "LA",
        "LBN": "LB",
        "LBR": "LR",
        "LBY": "LY",
        "LKA": "LK",
        "LSO": "LS",
        "LTU": "LT",
        "LUX": "LU",
        "LVA": "LV",
        "MAR": "MA",
        "MDA": "MD",
        "MDG": "MG",
        "MEX": "MX",
        "MKD": "MK",
        "MLI": "ML",
        "MMR": "MM",
        "MNE": "ME",
        "MNG": "MN",
        "MOZ": "MZ",
        "MRT": "MR",
        "MWI": "MW",
        "MYS": "MY",
        "NAM": "NA",
        "NCL": "NC",
        "NER": "NE",
        "NGA": "NG",
        "NIC": "NI",
        "NLD": "NL",
        "NOR": "NO",
        "NPL": "NP",
        "NZL": "NZ",
        "OMN": "OM",
        "PAK": "PK",
        "PAN": "PA",
        "PER": "PE",
        "PHL": "PH",
        "PNG": "PG",
        "POL": "PL",
        "PRI": "PR",
        "PRK": "KP",
        "PRT": "PT",
        "PRY": "PY",
        "PSX": "PS",
        "QAT": "QA",
        "ROU": "RO",
        "RUS": "RU",
        "RWA": "RW",
        "SAH": "EH",
        "SAU": "SA",
        "SDN": "SD",
        "SDS": "SS",
        "SEN": "SN",
        "SLB": "SB",
        "SLE": "SL",
        "SLV": "SV",
        "SOM": "SO",
        "SRB": "RS",
        "SUR": "SR",
        "SVK": "SK",
        "SVN": "SI",
        "SWE": "SE",
        "SWZ": "SZ",
        "SYR": "SY",
        "TCD": "TD",
        "TGO": "TG",
        "THA": "TH",
        "TJK": "TJ",
        "TKM": "TM",
        "TLS": "TL",
        "TTO": "TT",
        "TUN": "TN",
        "TUR": "TR",
        "TWN": "TW",
        "TZA": "TZ",
        "UGA": "UG",
        "UKR": "UA",
        "URY": "UY",
        "USA": "US",
        "UZB": "UZ",
        "VEN": "VE",
        "VNM": "VN",
        "VUT": "VU",
        "YEM": "YE",
        "ZAF": "ZA",
        "ZMB": "ZM",
        "ZWE": "ZW",
    ]

    /// Codepoint offset from an ASCII letter to its Unicode regional-
    /// indicator symbol (e.g. 'A' U+0041 → 🇦 U+1F1E6). Two of these in a row
    /// form a flag emoji on every platform Politica ships to.
    private static let regionalIndicatorOffset: UInt32 = 127_397

    /// The flag emoji for a country, built from its ISO 3166-1 alpha-2 code
    /// (e.g. "USA" → 🇺🇸). `nil` when the country has no alpha-2 mapping.
    static func flagEmoji(forCountryID id: String) -> String? {
        guard let iso2 = iso2ByCountryID[id] else { return nil }
        var scalars = String.UnicodeScalarView()
        for letter in iso2.uppercased().unicodeScalars {
            guard let scalar = UnicodeScalar(regionalIndicatorOffset + letter.value) else { return nil }
            scalars.append(scalar)
        }
        return String(scalars)
    }

    /// Rendered flag bitmaps, keyed by country id, so each country's flag is
    /// drawn once per launch rather than once per overlay redraw.
    private static var imageCache: [String: PlatformImage] = [:]

    /// A small square bitmap of a country's flag emoji, suitable as a
    /// `UIColor(patternImage:)` fill for its outline overlay. `nil` when the
    /// country has no flag emoji mapping.
    static func flagImage(forCountryID id: String, pointSize: CGFloat = 32) -> PlatformImage? {
        if let cached = imageCache[id] { return cached }
        guard let emoji = flagEmoji(forCountryID: id), let image = renderEmoji(emoji, pointSize: pointSize) else {
            return nil
        }
        imageCache[id] = image
        return image
    }

    private static func renderEmoji(_ emoji: String, pointSize: CGFloat) -> PlatformImage? {
        #if canImport(UIKit)
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: pointSize)]
        let size = (emoji as NSString).size(withAttributes: attributes)
        guard size.width > 0, size.height > 0 else { return nil }
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            (emoji as NSString).draw(at: .zero, withAttributes: attributes)
        }
        #elseif canImport(AppKit)
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: pointSize)]
        let size = (emoji as NSString).size(withAttributes: attributes)
        guard size.width > 0, size.height > 0 else { return nil }
        let image = NSImage(size: size)
        image.lockFocus()
        (emoji as NSString).draw(at: .zero, withAttributes: attributes)
        image.unlockFocus()
        return image
        #else
        return nil
        #endif
    }
}
