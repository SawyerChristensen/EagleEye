//
//  CuratedDirectoryFreshnessTests.swift
//  EagleEyeTests
//
//  Every hand-curated table in the app drifts silently as terms end and
//  leaders change — there is no live feed to fall back on. Each one now
//  stamps a `lastVerified` date; this test fails once any stamp is more
//  than six months old, which is the only signal that forces a re-audit.
//
//  When it fails: re-check that table against its authoritative source
//  (each file's header says where), correct anything that has moved, then
//  bump its `lastVerified`. Keep the list here and
//  `docs/CuratedDataInventory.md` in sync.
//

import Testing
import Foundation
@testable import Politica

struct CuratedDirectoryFreshnessTests {

    /// The hand-curated tables and the date each was last verified.
    static let stamps: [(name: String, lastVerified: Date)] = [
        ("GovernorDirectory", GovernorDirectory.lastVerified),
        ("ElectionDirectory", ElectionDirectory.lastVerified),
        ("CountryLeaderDirectory", CountryLeaderDirectory.lastVerified),
        ("CountryPoliticalProfileDirectory", CountryPoliticalProfileDirectory.lastVerified),
        ("CountryFlagDirectory", CountryFlagDirectory.lastVerified),
        ("MarketPerformanceService", MarketPerformanceService.lastVerified),
    ]

    @Test func everyCuratedDirectoryVerifiedWithinSixMonths() {
        let sixMonthsAgo = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
        for stamp in Self.stamps {
            #expect(
                stamp.lastVerified >= sixMonthsAgo,
                "\(stamp.name)'s curated data was last verified \(stamp.lastVerified.formatted(date: .abbreviated, time: .omitted)) — over six months ago. Re-audit it against its authoritative source (see the file header), correct any drift, then bump its `lastVerified`."
            )
        }
    }

    /// A stamp in the future means a date was mistyped.
    @Test func noStampIsInTheFuture() {
        let now = Date()
        for stamp in Self.stamps {
            #expect(stamp.lastVerified <= now, "\(stamp.name).lastVerified is set in the future")
        }
    }
}
