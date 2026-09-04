//
//  CountryLeaderDirectoryTests.swift
//  EagleEyeTests
//
//  Structural guardrails for the hand-curated `CountryLeaderDirectory`
//  snapshot. Like `ElectionDirectoryTests` / `CountryFlagDirectoryTests` /
//  `CountryPoliticalProfileDirectoryTests`, this pins the shape — every key
//  is a real `WorldBoundaries.json` country id, each key matches the
//  `countryID` on the leader it maps to, name/title are non-empty, no
//  country is catalogued twice, the documented dependent territories stay
//  out, and every distinct office `title` has a `Localizable.xcstrings`
//  key so it can be localized rather than rendering verbatim English — so a
//  bad edit fails loudly. The "is this the sitting leader" content audit is
//  the separate `CuratedDirectoryFreshnessTests` staleness stamp plus the
//  periodic hand refresh.
//

import Testing
import Foundation
@testable import Politica

struct CountryLeaderDirectoryTests {

    /// Every `CountryBoundary.id` bundled in `WorldBoundaries.json`.
    static let bundledCountryIDs: Set<String> = Set(
        CountryBoundaryLoader.loadCountries().map(\.id)
    )

    /// Dependent territories / entities without their own head of
    /// state/government, called out in the directory's header as
    /// intentionally absent: French Southern and Antarctic Lands, the
    /// Falkland Islands, Greenland, New Caledonia, Puerto Rico, Western
    /// Sahara, Antarctica, Northern Cyprus, and Somaliland.
    static let documentedExclusions: Set<String> = [
        "ATF", "FLK", "GRL", "NCL", "PRI", "SAH", "ATA", "CYN", "SOL",
    ]

    static let allLeaders: [CountryLeader] =
        Array(CountryLeaderDirectory.leadersByCountryID.values)

    @Test func bundleExposesCountryIDsToResolveAgainst() {
        #expect(Self.bundledCountryIDs.count > 150)
    }

    @Test func directoryIsNonEmpty() {
        #expect(CountryLeaderDirectory.leadersByCountryID.count > 150)
    }

    @Test func everyKeyResolvesAgainstWorldBoundaries() {
        for key in CountryLeaderDirectory.leadersByCountryID.keys {
            #expect(
                Self.bundledCountryIDs.contains(key),
                "CountryLeaderDirectory key \(key) is not a country in WorldBoundaries.json"
            )
        }
    }

    @Test func everyKeyIsAWellFormedAlpha3() {
        for key in CountryLeaderDirectory.leadersByCountryID.keys {
            #expect(
                key.count == 3 && key.allSatisfy { $0.isUppercase && $0.isLetter && $0.isASCII },
                "CountryLeaderDirectory key \(key) is not a 3-letter uppercase ASCII code"
            )
        }
    }

    @Test func everyKeyMatchesItsLeaderCountryID() {
        for (key, leader) in CountryLeaderDirectory.leadersByCountryID {
            #expect(
                leader.countryID == key,
                "leader filed under \(key) carries countryID \(leader.countryID)"
            )
            #expect(leader.id == key, "leader filed under \(key) has id \(leader.id)")
        }
    }

    @Test func nameAndTitleAreNonEmpty() {
        for (key, leader) in CountryLeaderDirectory.leadersByCountryID {
            #expect(
                !leader.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "empty name for \(key)"
            )
            #expect(
                !leader.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "empty title for \(key)"
            )
        }
    }

    @Test func noCountryIsCataloguedTwice() {
        let ids = Self.allLeaders.map(\.countryID)
        let duplicates = Dictionary(grouping: ids, by: { $0 })
            .filter { $0.value.count > 1 }
            .keys
            .sorted()
        #expect(
            duplicates.isEmpty,
            "country catalogued more than once in CountryLeaderDirectory: \(duplicates)"
        )
    }

    @Test func documentedDependentTerritoriesHaveNoLeader() {
        for id in Self.documentedExclusions {
            #expect(
                Self.bundledCountryIDs.contains(id),
                "\(id) is no longer bundled — refresh the exclusion list against WorldBoundaries.json"
            )
            #expect(
                CountryLeaderDirectory.leadersByCountryID[id] == nil,
                "\(id) has no independent head of state/government but is mapped in CountryLeaderDirectory"
            )
            #expect(
                CountryLeaderDirectory.leader(forCountryID: id) == nil,
                "CountryLeaderDirectory.leader returned a leader for \(id)"
            )
        }
    }

    @Test func leaderLookupReturnsTheCuratedEntry() {
        let usa = CountryLeaderDirectory.leader(forCountryID: "USA")
        #expect(usa?.countryID == "USA")
        #expect(usa?.id == "USA")
        #expect(CountryLeaderDirectory.leader(forCountryID: "ZZZ") == nil)
        #expect(CountryLeaderDirectory.leader(forCountryID: "") == nil)
    }

    /// Every distinct office `title` must exist as a key in
    /// `Localizable.xcstrings`, or `CountryLeader.localizedTitle` renders
    /// raw English in `es`/`de`/… builds (see `CountryLeader`'s header).
    @Test func everyDistinctTitleHasALocalizableCatalogKey() throws {
        let catalogKeys = try Self.localizableCatalogKeys()
        let titles = Set(CountryLeaderDirectory.leadersByCountryID.values.map(\.title))
        for title in titles.sorted() {
            #expect(
                catalogKeys.contains(title),
                "office title \"\(title)\" has no key in Localizable.xcstrings — CountryLeader.localizedTitle will render verbatim English"
            )
        }
    }

    @Test func lastVerifiedIsNotInTheFuture() {
        #expect(CountryLeaderDirectory.lastVerified <= Date())
    }

    // MARK: - Helpers

    /// The top-level string keys declared in `EagleEye/Localizable.xcstrings`,
    /// read from source (the catalog is compiled away in the test bundle).
    static func localizableCatalogKeys(file: StaticString = #filePath) throws -> Set<String> {
        let repoRoot = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()   // EagleEyeTests/
            .deletingLastPathComponent()   // repo root
        let url = repoRoot
            .appendingPathComponent("EagleEye")
            .appendingPathComponent("Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        struct Catalog: Decodable {
            struct Entry: Decodable {}
            let strings: [String: Entry]
        }
        return Set(try JSONDecoder().decode(Catalog.self, from: data).strings.keys)
    }
}
