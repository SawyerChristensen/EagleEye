//
//  HomeBriefingTests.swift
//  EagleEyeTests
//
//  Covers the data behind the home feed's briefing strip:
//
//    • `ElectionDirectory.nextElection` / `daysUntil` — the countdown counts
//      whole UTC calendar days, reads 0 on election day itself, and rolls over
//      to the following election the day after;
//    • `Election.displayDate` lands on the election's own calendar day in the
//      device's time zone (the stored midnight-UTC instant renders as the day
//      *before* anywhere west of Greenwich);
//    • `BriefingVote.latest` merges the delegation's votes newest first, honors
//      the cap, and limits each member so the House can't crowd out the Senate.
//

import Testing
import Foundation
@testable import Politica

struct HomeBriefingTests {

    private func utc(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private var pacificCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    // MARK: - Election countdown

    /// The countdown follows the viewer's calendar day. 9 pm Pacific on Sep 17
    /// is already Sep 18 in UTC; counting from the UTC day read 46, a day early.
    @Test func countdownUsesTheViewersDayNotUTCs() throws {
        let evening = try #require(pacificCalendar.date(from: DateComponents(year: 2026, month: 9, day: 17, hour: 21)))
        let election = try #require(ElectionDirectory.nextElection(forCountryID: "USA", on: evening, calendar: pacificCalendar))
        #expect(ElectionDirectory.daysUntil(election, from: evening, calendar: pacificCalendar) == 47)
    }

    /// 7 pm Pacific on Election Day is Nov 4 in UTC — the polls are still open
    /// and the election must still be "today", not gone.
    @Test func electionDayEveningIsStillElectionDay() throws {
        let evening = try #require(pacificCalendar.date(from: DateComponents(year: 2026, month: 11, day: 3, hour: 19)))
        let election = try #require(ElectionDirectory.nextElection(forCountryID: "USA", on: evening, calendar: pacificCalendar))
        #expect(election.office == "U.S. Midterm General Election")
        #expect(ElectionDirectory.daysUntil(election, from: evening, calendar: pacificCalendar) == 0)
    }

    @Test func nextElectionIsTheMidtermUntilItPasses() throws {
        let before = try #require(ElectionDirectory.nextElection(forCountryID: "USA", on: utc(2026, 9, 18), calendar: utcCalendar))
        #expect(before.office == "U.S. Midterm General Election")
        #expect(ElectionDirectory.daysUntil(before, from: utc(2026, 9, 18), calendar: utcCalendar) == 46)
    }

    @Test func electionDayItselfCountsAsZeroDaysAllDay() throws {
        let evening = utc(2026, 11, 3, hour: 23)
        let election = try #require(ElectionDirectory.nextElection(forCountryID: "USA", on: evening, calendar: utcCalendar))
        #expect(election.office == "U.S. Midterm General Election")
        #expect(ElectionDirectory.daysUntil(election, from: evening, calendar: utcCalendar) == 0)
    }

    @Test func dayAfterRollsOverToTheFollowingElection() throws {
        let next = try #require(ElectionDirectory.nextElection(forCountryID: "USA", on: utc(2026, 11, 4), calendar: utcCalendar))
        #expect(next.office == "U.S. Presidential General Election")
    }

    @Test func unknownCountryHasNoNextElection() {
        #expect(ElectionDirectory.nextElection(forCountryID: "ZZZ") == nil)
    }

    @Test func displayDateKeepsTheElectionsOwnCalendarDay() throws {
        let midterm = try #require(ElectionDirectory.electionsByCountryID["USA"]?.first)
        let shown = Calendar.current.dateComponents([.year, .month, .day], from: midterm.displayDate)
        #expect(shown.year == 2026)
        #expect(shown.month == 11)
        #expect(shown.day == 3)
    }

    // MARK: - Briefing votes

    private func member(_ name: String, votes: [VoteRecord]) -> Representative {
        Representative(name: name, party: .democrat, office: .representative, state: "Oregon", officeLatitude: 0, officeLongitude: 0, keyVotes: votes)
    }

    private func vote(_ title: String, daysAgo: Double) -> VoteRecord {
        VoteRecord(billTitle: title, position: .yea, date: Date(timeIntervalSinceNow: -daysAgo * 86_400))
    }

    @Test func latestVotesMergeTheDelegationNewestFirst() {
        let a = member("A Person", votes: [vote("a1", daysAgo: 1), vote("a2", daysAgo: 10)])
        let b = member("B Person", votes: [vote("b1", daysAgo: 3)])
        let merged = BriefingVote.latest(from: [a, b])
        #expect(merged.map(\.vote.billTitle) == ["a1", "b1", "a2"])
        #expect(merged[1].representative.name == "B Person")
    }

    @Test func noMemberCrowdsTheOthersOut() {
        let busy = member("House Person", votes: (0..<10).map { vote("h\($0)", daysAgo: Double($0)) })
        let quiet = member("Senate Person", votes: [vote("s1", daysAgo: 40)])
        let merged = BriefingVote.latest(from: [busy, quiet])
        #expect(merged.filter { $0.representative.name == "House Person" }.count == 3)
        #expect(merged.contains { $0.representative.name == "Senate Person" })
    }

    @Test func latestVotesHonorTheCap() {
        let many = member("A Person", votes: (0..<20).map { vote("v\($0)", daysAgo: Double($0)) })
        #expect(BriefingVote.latest(from: [many], limit: 5, perMember: 20).count == 5)
        #expect(BriefingVote.latest(from: []).isEmpty)
    }
}
