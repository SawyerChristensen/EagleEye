//
//  DynamicLocalizationKeyTests.swift
//  EagleEyeTests
//
//  Some display strings are looked up at run time from a value rather than
//  written as a literal — `PolicyArea.localizedName(for:)`, vote positions,
//  member titles in the call script. The compiler never extracts those, so
//  nothing stops one from being missing in `Localizable.xcstrings` and quietly
//  rendering English. This pins every such value to a catalog key;
//  `StringCatalogCoverageTests` then guarantees each key is fully translated.
//

import Testing
import Foundation
@testable import Politica

struct DynamicLocalizationKeyTests {

    private static func catalogKeys(file: StaticString = #filePath) throws -> Set<String> {
        let url = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("EagleEye/Localizable.xcstrings")
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let strings = try #require(root?["strings"] as? [String: Any])
        return Set(strings.keys)
    }

    @Test func everyPolicyAreaHasACatalogKey() throws {
        let keys = try Self.catalogKeys()
        let missing = PolicyArea.allCases.map(\.rawValue).filter { !keys.contains($0) }
        #expect(missing.isEmpty, "Policy areas with no catalog key: \(missing)")
    }

    @Test func everyVotePositionHasACatalogKey() throws {
        let keys = try Self.catalogKeys()
        let positions: [VotePosition] = [.yea, .nay, .present, .notVoting]
        let missing = positions.map(\.rawValue).filter { !keys.contains($0) }
        #expect(missing.isEmpty, "Vote positions with no catalog key: \(missing)")
    }

    @Test func memberTitlesUsedByTheCallScriptHaveCatalogKeys() throws {
        let keys = try Self.catalogKeys()
        for title in ["Senator", "Representative", "Delegate", "Resident Commissioner"] {
            #expect(keys.contains(title), "Missing catalog key for member title \(title)")
        }
    }

    /// The cosponsor party-split legend keys its labels off `Party.rawValue`.
    @Test func everyPartyHasACatalogKey() throws {
        let keys = try Self.catalogKeys()
        let parties: [Party] = [.democrat, .republican, .independent]
        let missing = parties.map(\.rawValue).filter { !keys.contains($0) }
        #expect(missing.isEmpty, "Parties with no catalog key: \(missing)")
    }

    @Test func unknownTopicsPassThroughUnchanged() {
        #expect(PolicyArea.localizedName(for: "Some Future Area") == "Some Future Area")
    }
}
