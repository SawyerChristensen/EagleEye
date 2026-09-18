//
//  CongressCalendarTests.swift
//  EagleEyeTests
//
//  Pins `CongressCalendarDirectory` against the two official calendars it was
//  transcribed from (senate.gov's tentative 2026 schedule; the House Majority
//  Leader's calendar updated Sep 16 2026):
//
//    • the Senate is in recess inside a listed period, returns on the first
//      weekday after it, and chains across back-to-back periods;
//    • the House is in recess across a long gap between session days, but an
//      ordinary Friday–Monday gap is not a recess;
//    • once the House has no more session days, the return date is unknown;
//    • outside the verified window the answer is `.unknown`, never a guess;
//    • days are read in Eastern time wherever the device is;
//    • the data is internally consistent, and goes stale loudly.
//

import Testing
import Foundation
@testable import Politica

struct CongressCalendarTests {

    typealias Day = CongressCalendarDirectory.CalendarDay
    private func status(_ chamber: Chamber, _ y: Int, _ m: Int, _ d: Int) -> CongressCalendarDirectory.Status {
        CongressCalendarDirectory.status(of: chamber, on: Day(y, m, d))
    }

    // MARK: - Senate

    @Test func senateLegislativePeriodAndSingleDayRecess() {
        #expect(status(.senate, 2026, 9, 18) == .legislativePeriod)
        // Sep 21 is a one-day non-legislative period; back Tuesday the 22nd.
        #expect(status(.senate, 2026, 9, 21) == .recess(through: Day(2026, 9, 21), returns: Day(2026, 9, 22)))
    }

    @Test func senateOctoberRecessReturnsTheMondayAfter() {
        // Oct 5 – Nov 6 (a Friday) → back Monday Nov 9.
        #expect(status(.senate, 2026, 10, 20) == .recess(through: Day(2026, 11, 6), returns: Day(2026, 11, 9)))
    }

    @Test func senateYearEndRecessHasNoKnownReturn() {
        #expect(status(.senate, 2026, 12, 24) == .recess(through: Day(2026, 12, 31), returns: nil))
    }

    // MARK: - House

    @Test func houseIsInRecessFromMidSeptemberUntilOctoberFirst() {
        #expect(status(.house, 2026, 9, 16) == .legislativePeriod)      // a session day
        #expect(status(.house, 2026, 9, 18) == .recess(through: Day(2026, 9, 30), returns: Day(2026, 10, 1)))
        #expect(status(.house, 2026, 10, 1) == .legislativePeriod)
        // …and then out through the election, back Nov 9.
        #expect(status(.house, 2026, 10, 20) == .recess(through: Day(2026, 11, 8), returns: Day(2026, 11, 9)))
    }

    @Test func anOrdinaryLongWeekendIsNotARecess() {
        // Friday Dec 4: next session day is Tuesday Dec 8 (4 days) → a recess-length gap…
        #expect(status(.house, 2026, 12, 4) == .recess(through: Day(2026, 12, 7), returns: Day(2026, 12, 8)))
        // …but Saturday Dec 12 → Monday Dec 14 is just a weekend.
        #expect(status(.house, 2026, 12, 12) == .legislativePeriod)
        // Friday Nov 13 → Tuesday Nov 17 is 4 days; Saturday Nov 14 is 3.
        #expect(status(.house, 2026, 11, 14) == .legislativePeriod)
    }

    @Test func houseAfterItsLastSessionDayHasNoKnownReturn() {
        #expect(status(.house, 2026, 12, 22) == .recess(through: Day(2026, 12, 31), returns: nil))
    }

    // MARK: - Verified window

    @Test func outsideTheVerifiedWindowIsUnknown() {
        #expect(status(.house, 2026, 9, 1) == .unknown)       // before the transcribed range
        #expect(status(.house, 2027, 1, 5) == .unknown)
        #expect(status(.senate, 2027, 1, 5) == .unknown)
        #expect(status(.senate, 2025, 12, 31) == .unknown)
    }

    // MARK: - Time zone

    @Test func daysAreReadInEasternTime() throws {
        // 03:30 UTC on Sep 22 is still 11:30 pm on Sep 21 in Washington.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let instant = try #require(utc.date(from: DateComponents(year: 2026, month: 9, day: 22, hour: 3, minute: 30)))
        #expect(Day(date: instant) == Day(2026, 9, 21))
        #expect(CongressCalendarDirectory.status(of: .senate, on: instant) == .recess(through: Day(2026, 9, 21), returns: Day(2026, 9, 22)))
    }

    // MARK: - Data hygiene

    @Test func senatePeriodsAreOrderedAndDisjoint() {
        let periods = CongressCalendarDirectory.senateRecesses
        for period in periods { #expect(period.start <= period.end) }
        for (earlier, later) in zip(periods, periods.dropFirst()) {
            #expect(earlier.end < later.start)
        }
    }

    @Test func houseSessionDaysAreOrderedWeekdaysInsideTheWindow() {
        let days = CongressCalendarDirectory.houseSessionDays
        #expect(days == days.sorted())
        #expect(Set(days).count == days.count)
        for day in days {
            #expect(!day.isWeekend)
            #expect(day >= CongressCalendarDirectory.houseVerifiedFrom && day <= CongressCalendarDirectory.houseVerifiedThrough)
        }
    }

    /// Both chambers publish a new calendar each December. Once everything here
    /// is in the past the card silently disappears, which is safe — but this
    /// fails so someone transcribes the next year instead of never noticing.
    @Test func calendarStillCoversToday() {
        let today = Day(date: Date())
        #expect(
            today <= CongressCalendarDirectory.senateVerifiedThrough,
            "CongressCalendarDirectory has run out. Transcribe the new Senate schedule (senate.gov/legislative/<year>_schedule.htm) and the House Majority Leader's calendar, then bump lastVerified."
        )
    }
}
