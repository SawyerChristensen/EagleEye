//
//  HomeFeedLegislatureTests.swift
//  EagleEyeTests
//
//  Structural guardrails for `HomeFeedLegislature` (`Views/Bills/`), the Home
//  feed's globe-switcher enum. It carries three hand-maintained parallel
//  switches — `menuTitle`, `countryID` (via `flag`), and `freeLegislature(for:)`
//  — with no other coverage. This pins: every case has a non-empty menu title;
//  every case resolves a real flag emoji (a `🏛️` fallback means a broken
//  `countryID`); `allCases` carries exactly one entry per shipped legislature;
//  and the region → free-legislature map routes each shipped country's region
//  identifier to the matching case and everything else to `.unitedStates`.
//

import Testing
import Foundation
@testable import Politica

struct HomeFeedLegislatureTests {

    /// The `🏛️` classical-building emoji `flag` falls back to when
    /// `CountryFlagDirectory` can't resolve the case's `countryID`.
    static let flagFallback = "🏛️"

    /// The Unicode regional-indicator block (🇦 … 🇿).
    static let regionalIndicatorRange: ClosedRange<UInt32> = 0x1F1E6...0x1F1FF

    /// Every shipped legislature and the `Locale` region identifier whose users
    /// read its feed for free. Kept here, independent of the enum's own switch,
    /// so a drift in either direction trips.
    static let regionByCase: [HomeFeedLegislature: String] = [
        .unitedStates: "US",
        .unitedKingdom: "GB",
        .canada: "CA",
        .ireland: "IE",
        .australia: "AU",
        .germany: "DE",
        .brazil: "BR",
        .netherlands: "NL",
        .sweden: "SE",
        .norway: "NO",
        .france: "FR",
    ]

    @Test func everyCaseHasANonEmptyMenuTitle() {
        for legislature in HomeFeedLegislature.allCases {
            #expect(
                !legislature.menuTitle.trimmingCharacters(in: .whitespaces).isEmpty,
                "\(legislature) has an empty menuTitle"
            )
        }
    }

    @Test func everyCaseResolvesARealFlagEmoji() {
        for legislature in HomeFeedLegislature.allCases {
            #expect(
                legislature.flag != Self.flagFallback,
                "\(legislature) fell back to \(Self.flagFallback) — its countryID no longer resolves in CountryFlagDirectory"
            )

            let scalars = Array(legislature.flag.unicodeScalars)
            #expect(
                scalars.count == 2,
                "flag for \(legislature) is \(scalars.count) scalars, expected 2 regional indicators"
            )
            for scalar in scalars {
                #expect(
                    Self.regionalIndicatorRange.contains(scalar.value),
                    "flag scalar U+\(String(scalar.value, radix: 16, uppercase: true)) for \(legislature) is outside the regional-indicator block"
                )
            }
        }
    }

    @Test func idMirrorsRawValue() {
        for legislature in HomeFeedLegislature.allCases {
            #expect(legislature.id == legislature.rawValue)
        }
    }

    @Test func allCasesCarriesOneEntryPerShippedLegislature() {
        #expect(
            HomeFeedLegislature.allCases.count == Self.regionByCase.count,
            "allCases has \(HomeFeedLegislature.allCases.count) cases but the test's region map has \(Self.regionByCase.count) — one of them drifted"
        )
        for legislature in HomeFeedLegislature.allCases {
            #expect(
                Self.regionByCase[legislature] != nil,
                "\(legislature) has no region mapping in the test — add it (or its Locale region) here"
            )
        }
    }

    @Test func freeLegislatureMapsEachShippedRegionToItsCase() {
        for (legislature, region) in Self.regionByCase {
            #expect(
                HomeFeedLegislature.freeLegislature(forRegion: region) == legislature,
                "region \(region) should map to \(legislature)"
            )
        }
    }

    @Test func freeLegislatureFallsBackToUnitedStatesForUnshippedOrMissingRegions() {
        #expect(HomeFeedLegislature.freeLegislature(forRegion: nil) == .unitedStates)
        #expect(HomeFeedLegislature.freeLegislature(forRegion: "JP") == .unitedStates)
        #expect(HomeFeedLegislature.freeLegislature(forRegion: "") == .unitedStates)
        // Region identifiers are upper-case; a lower-case "gb" must not match.
        #expect(HomeFeedLegislature.freeLegislature(forRegion: "gb") == .unitedStates)
    }

    @Test func freeForCurrentRegionMatchesTheRegionHelper() {
        #expect(
            HomeFeedLegislature.freeForCurrentRegion
                == HomeFeedLegislature.freeLegislature(forRegion: Locale.current.region?.identifier)
        )
    }
}
