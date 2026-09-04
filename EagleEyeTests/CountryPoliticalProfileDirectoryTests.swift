//
//  CountryPoliticalProfileDirectoryTests.swift
//  EagleEyeTests
//
//  Structural guardrails for the hand-curated `CountryPoliticalProfileDirectory`
//  table. Like `ElectionDirectoryTests` / `CountryFlagDirectoryTests`, this pins
//  the shape — every key is a real `WorldBoundaries.json` country id, each key
//  matches the `countryID` on the profile it maps to, all four prose fields are
//  non-empty, no country is catalogued twice, and the documented dependent
//  territories stay out — so a bad edit fails loudly. The value-level "is this
//  government structure still accurate" audit is the separate
//  `CuratedDirectoryFreshnessTests` staleness stamp.
//

import Testing
import Foundation
@testable import Politica

struct CountryPoliticalProfileDirectoryTests {

    /// Every `CountryBoundary.id` bundled in `WorldBoundaries.json`.
    static let bundledCountryIDs: Set<String> = Set(
        CountryBoundaryLoader.loadCountries().map(\.id)
    )

    /// Dependent territories with no independent government, called out in the
    /// directory's header as intentionally absent (the sheet falls back to a
    /// "no profile on record yet" state for them).
    static let documentedExclusions: Set<String> = ["PRI", "FLK", "GRL"]

    static let allProfiles: [CountryPoliticalProfile] =
        Array(CountryPoliticalProfileDirectory.profilesByCountryID.values)

    @Test func bundleExposesCountryIDsToResolveAgainst() {
        #expect(Self.bundledCountryIDs.count > 150)
    }

    @Test func directoryIsNonEmpty() {
        #expect(CountryPoliticalProfileDirectory.profilesByCountryID.count > 100)
    }

    @Test func everyKeyResolvesAgainstWorldBoundaries() {
        for key in CountryPoliticalProfileDirectory.profilesByCountryID.keys {
            #expect(
                Self.bundledCountryIDs.contains(key),
                "CountryPoliticalProfileDirectory key \(key) is not a country in WorldBoundaries.json"
            )
        }
    }

    @Test func everyKeyIsAWellFormedAlpha3() {
        for key in CountryPoliticalProfileDirectory.profilesByCountryID.keys {
            #expect(
                key.count == 3 && key.allSatisfy { $0.isUppercase && $0.isLetter && $0.isASCII },
                "CountryPoliticalProfileDirectory key \(key) is not a 3-letter uppercase ASCII code"
            )
        }
    }

    @Test func everyKeyMatchesItsProfileCountryID() {
        for (key, profile) in CountryPoliticalProfileDirectory.profilesByCountryID {
            #expect(
                profile.countryID == key,
                "profile filed under \(key) carries countryID \(profile.countryID)"
            )
        }
    }

    @Test func everyProseFieldIsNonEmpty() {
        for (key, profile) in CountryPoliticalProfileDirectory.profilesByCountryID {
            for (label, value) in [
                ("governmentType", profile.governmentType),
                ("executiveBranch", profile.executiveBranch),
                ("legislativeBranch", profile.legislativeBranch),
                ("judicialBranch", profile.judicialBranch),
            ] {
                #expect(
                    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "empty \(label) for \(key)"
                )
            }
        }
    }

    @Test func noCountryIsCataloguedTwice() {
        let ids = Self.allProfiles.map(\.countryID)
        let duplicates = Dictionary(grouping: ids, by: { $0 })
            .filter { $0.value.count > 1 }
            .keys
            .sorted()
        #expect(
            duplicates.isEmpty,
            "country catalogued more than once in CountryPoliticalProfileDirectory: \(duplicates)"
        )
    }

    @Test func documentedDependentTerritoriesHaveNoProfile() {
        for id in Self.documentedExclusions {
            #expect(
                Self.bundledCountryIDs.contains(id),
                "\(id) is no longer bundled — refresh the exclusion list against WorldBoundaries.json"
            )
            #expect(
                CountryPoliticalProfileDirectory.profilesByCountryID[id] == nil,
                "\(id) has no independent government but is mapped in CountryPoliticalProfileDirectory"
            )
            #expect(
                CountryPoliticalProfileDirectory.profile(forCountryID: id) == nil,
                "CountryPoliticalProfileDirectory.profile returned a profile for \(id)"
            )
        }
    }

    @Test func profileLookupReturnsTheCuratedEntry() {
        let usa = CountryPoliticalProfileDirectory.profile(forCountryID: "USA")
        #expect(usa?.countryID == "USA")
        #expect(usa?.id == "USA")
        #expect(CountryPoliticalProfileDirectory.profile(forCountryID: "ZZZ") == nil)
        #expect(CountryPoliticalProfileDirectory.profile(forCountryID: "") == nil)
    }

    @Test func lastVerifiedIsNotInTheFuture() {
        #expect(CountryPoliticalProfileDirectory.lastVerified <= Date())
    }
}
