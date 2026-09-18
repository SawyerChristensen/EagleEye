//
//  MemberComparisonTests.swift
//  EagleEyeTests
//
//  Pins `MemberComparison`: members are matched bill-by-bill (case-insensitive
//  on the measure type, across chambers), only votes where *both* took a side
//  count toward agreement, splits are exactly the opposite-side votes, a bill
//  voted on twice is counted once, and no overlap yields no percentage.
//

import Testing
import Foundation
@testable import Politica

struct MemberComparisonTests {

    private func vote(_ number: String, _ position: VotePosition, type: String = "HR", daysAgo: Double = 1) -> VoteRecord {
        VoteRecord(billTitle: "Bill \(number) — H.R. \(number)", position: position, date: Date(timeIntervalSince1970: 1_790_000_000 - daysAgo * 86_400), question: "On Passage", congress: 119, type: type, number: number)
    }

    private func member(_ name: String, _ office: Office, _ votes: [VoteRecord]) -> Representative {
        Representative(name: name, party: .democrat, office: office, state: "Oregon", officeLatitude: 0, officeLongitude: 0, keyVotes: votes)
    }

    @Test func agreementCountsOnlyVotesWhereBothTookASide() {
        let a = member("A", .senator, [vote("1", .yea), vote("2", .yea), vote("3", .nay), vote("4", .yea), vote("9", .yea)])
        let b = member("B", .senator, [vote("1", .yea), vote("2", .nay), vote("3", .nay), vote("4", .notVoting), vote("8", .yea)])
        let comparison = MemberComparison(a, b)

        #expect(comparison.sharedVotes.count == 4)       // bills 1–4; 8 and 9 aren't shared
        #expect(comparison.decided.count == 3)           // bill 4: B didn't vote
        #expect(comparison.agreedCount == 2)
        #expect(comparison.agreementPercent == 67)
        #expect(comparison.splits.map(\.billTitle) == ["Bill 2 — H.R. 2"])
        #expect(comparison.splits.first?.first == .yea)
        #expect(comparison.splits.first?.second == .nay)
    }

    @Test func matchesAcrossChambersAndTypeCasing() {
        let senator = member("S", .senator, [vote("5334", .nay, type: "hr")])
        let house = member("H", .representative, [vote("5334", .nay, type: "HR")])
        #expect(MemberComparison(senator, house).agreementPercent == 100)
    }

    @Test func aBillVotedOnTwiceCountsOnce() {
        let a = member("A", .representative, [vote("1", .nay, daysAgo: 0), vote("1", .yea, daysAgo: 30)])
        let b = member("B", .representative, [vote("1", .nay, daysAgo: 0)])
        let comparison = MemberComparison(a, b)
        #expect(comparison.sharedVotes.count == 1)
        // The most recent vote on the measure is the one compared.
        #expect(comparison.agreedCount == 1)
    }

    @Test func noOverlapMeansNoPercentage() {
        let a = member("A", .senator, [vote("1", .yea)])
        let b = member("B", .representative, [vote("2", .yea)])
        let comparison = MemberComparison(a, b)
        #expect(comparison.sharedVotes.isEmpty)
        #expect(comparison.agreementPercent == nil)
    }

    @Test func sharedVotesAreNewestFirst() {
        let a = member("A", .senator, [vote("1", .yea, daysAgo: 9), vote("2", .yea, daysAgo: 2)])
        let b = member("B", .senator, [vote("2", .yea, daysAgo: 2), vote("1", .yea, daysAgo: 9)])
        #expect(MemberComparison(a, b).sharedVotes.map(\.billTitle) == ["Bill 2 — H.R. 2", "Bill 1 — H.R. 1"])
    }
}
