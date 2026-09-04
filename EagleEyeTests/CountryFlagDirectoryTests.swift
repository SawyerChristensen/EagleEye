//
//  CountryFlagDirectoryTests.swift
//  EagleEyeTests
//
//  Structural guardrails for `CountryFlagDirectory`'s hand-maintained
//  ISO 3166-1 alpha-3 → alpha-2 map. Like `ElectionDirectoryTests`, this
//  pins the shape — every key is a real `WorldBoundaries.json` country id,
//  every value is a well-formed, unique alpha-2 code, the documented
//  no-alpha-2 territories stay excluded — and it exercises the
//  `flagEmoji` round-trip so a bad edit fails loudly. The "is this the
//  right code" audit is the separate `CuratedDirectoryFreshnessTests`
//  staleness stamp.
//

import Testing
import Foundation
@testable import Politica

struct CountryFlagDirectoryTests {

    /// Every `CountryBoundary.id` bundled in `WorldBoundaries.json`.
    static let bundledCountryIDs: Set<String> = Set(
        CountryBoundaryLoader.loadCountries().map(\.id)
    )

    /// Natural Earth ids for the disputed/unrecognized territories that
    /// have no ISO 3166-1 alpha-2 code and must stay out of the map.
    static let documentedExclusions: Set<String> = ["ATA", "CYN", "SOL"]

    /// The Unicode regional-indicator block (🇦 … 🇿).
    static let regionalIndicatorRange: ClosedRange<UInt32> = 0x1F1E6...0x1F1FF

    @Test func bundleExposesCountryIDsToResolveAgainst() {
        #expect(Self.bundledCountryIDs.count > 150)
    }

    @Test func everyKeyResolvesAgainstWorldBoundaries() {
        for key in CountryFlagDirectory.iso2ByCountryID.keys {
            #expect(
                Self.bundledCountryIDs.contains(key),
                "CountryFlagDirectory key \(key) is not a country in WorldBoundaries.json"
            )
        }
    }

    @Test func everyKeyIsAWellFormedAlpha3() {
        for key in CountryFlagDirectory.iso2ByCountryID.keys {
            #expect(
                key.count == 3 && key.allSatisfy { $0.isUppercase && $0.isLetter && $0.isASCII },
                "CountryFlagDirectory key \(key) is not a 3-letter uppercase ASCII code"
            )
        }
    }

    @Test func everyValueIsAWellFormedAlpha2() {
        for (key, iso2) in CountryFlagDirectory.iso2ByCountryID {
            #expect(
                iso2.count == 2 && iso2.allSatisfy { $0.isUppercase && $0.isLetter && $0.isASCII },
                "CountryFlagDirectory[\(key)] = \"\(iso2)\" is not a 2-letter uppercase ASCII code"
            )
        }
    }

    @Test func alpha2CodesAreUnique() {
        let values = Array(CountryFlagDirectory.iso2ByCountryID.values)
        let duplicates = Dictionary(grouping: values, by: { $0 })
            .filter { $0.value.count > 1 }
            .keys
            .sorted()
        #expect(
            duplicates.isEmpty,
            "duplicate alpha-2 code in CountryFlagDirectory: \(duplicates)"
        )
    }

    @Test func documentedNoAlpha2TerritoriesAreExcluded() {
        for id in Self.documentedExclusions {
            #expect(
                Self.bundledCountryIDs.contains(id),
                "\(id) is no longer bundled — refresh the exclusion list against WorldBoundaries.json"
            )
            #expect(
                CountryFlagDirectory.iso2ByCountryID[id] == nil,
                "\(id) has no ISO 3166-1 alpha-2 code but is mapped in CountryFlagDirectory"
            )
            #expect(
                CountryFlagDirectory.flagEmoji(forCountryID: id) == nil,
                "CountryFlagDirectory.flagEmoji returned a flag for \(id), which has no alpha-2 code"
            )
        }
    }

    /// Only the three documented territories may be missing a flag; a new
    /// bundled country without a mapping should trip this.
    @Test func everyOtherBundledCountryHasAMapping() {
        let unmapped = Self.bundledCountryIDs
            .subtracting(CountryFlagDirectory.iso2ByCountryID.keys)
            .subtracting(Self.documentedExclusions)
        #expect(
            unmapped.isEmpty,
            "bundled countries with no CountryFlagDirectory mapping: \(unmapped.sorted())"
        )
    }

    @Test func flagEmojiRoundTripsToAPairOfRegionalIndicators() {
        for (key, iso2) in CountryFlagDirectory.iso2ByCountryID {
            guard let emoji = CountryFlagDirectory.flagEmoji(forCountryID: key) else {
                Issue.record("CountryFlagDirectory.flagEmoji returned nil for mapped country \(key)")
                continue
            }
            let scalars = Array(emoji.unicodeScalars)
            #expect(
                scalars.count == 2,
                "flag for \(key) is \(scalars.count) scalars, expected 2 regional indicators"
            )
            guard scalars.count == 2 else { continue }

            for scalar in scalars {
                #expect(
                    Self.regionalIndicatorRange.contains(scalar.value),
                    "flag scalar U+\(String(scalar.value, radix: 16, uppercase: true)) for \(key) is outside the regional-indicator block"
                )
            }

            // Recover the alpha-2 code from the emoji and confirm it matches.
            let recovered = String(
                scalars.compactMap { scalar -> Character? in
                    guard Self.regionalIndicatorRange.contains(scalar.value),
                          let letter = UnicodeScalar(scalar.value - Self.regionalIndicatorRange.lowerBound + 0x41)
                    else { return nil }
                    return Character(letter)
                }
            )
            #expect(
                recovered == iso2,
                "flag for \(key) decodes to \"\(recovered)\" but its mapping says \"\(iso2)\""
            )
        }
    }

    @Test func unmappedCountryHasNoFlag() {
        #expect(CountryFlagDirectory.flagEmoji(forCountryID: "ZZZ") == nil)
        #expect(CountryFlagDirectory.flagEmoji(forCountryID: "") == nil)
    }

    @Test func lastVerifiedIsNotInTheFuture() {
        #expect(CountryFlagDirectory.lastVerified <= Date())
    }
}
