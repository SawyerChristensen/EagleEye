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

    /// December 21, 2026: house.gov's calendar and the curated one both had the
    /// week as district work, and the House came in that day to vote on sixteen
    /// bills. Its floor schedule for the week is what said so.
    @Test func aFloorScheduleForTheWeekMeansTheHouseMeets() throws {
        func schedule(_ week: String, items: Int) throws -> HouseFloorSchedule {
            let rows = String(repeating: "<floor-item><legis-num>S. 4035</legis-num><floor-text>DEATH BETS Act</floor-text></floor-item>", count: items)
            let xml = #"<floorschedule congress-num="119" week-date="\#(week)"><category type="suspension">\#(rows)</category></floorschedule>"#
            return try #require(HouseFloorScheduleParser.parse(Data(xml.utf8)))
        }
        let monday = CongressCalendarDirectory.easternCalendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 15))!
        let calendarOnly = CongressCalendarDirectory.houseStatus(on: monday, live: nil, floorSchedule: nil)
        guard case .recess = calendarOnly else { Issue.record("expected the calendar to say recess"); return }

        #expect(CongressCalendarDirectory.houseStatus(on: monday, live: nil, floorSchedule: try schedule("2026-12-21", items: 16)) == .legislativePeriod)
        let friday = monday.addingTimeInterval(4 * 86_400)
        #expect(CongressCalendarDirectory.houseStatus(on: friday, live: nil, floorSchedule: try schedule("2026-12-21", items: 16)) == .legislativePeriod)
        // Last week's schedule, or an empty one, says nothing about this week.
        #expect(CongressCalendarDirectory.houseStatus(on: monday, live: nil, floorSchedule: try schedule("2026-12-14", items: 55)) == calendarOnly)
        #expect(CongressCalendarDirectory.houseStatus(on: monday, live: nil, floorSchedule: try schedule("2026-12-21", items: 0)) == calendarOnly)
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

    // MARK: - Live overlay

    private static let senateXML = """
    <?xml version="1.0" encoding="UTF-8"?><schedule>
        <title>Tentative 2027 Legislative Schedule</title>
        <year>2027</year>
        <dates>
           <date><beginDate>2027-02-15</beginDate><endDate>2027-02-19</endDate><action/><note>Presidents' Day</note></date>
           <date><beginDate>2027-01-18</beginDate><endDate>2027-01-22</endDate><action>State Work Period</action><note/></date>
           <date><beginDate>2027-06-18</beginDate><endDate></endDate><action/><note>Juneteenth</note></date>
           <date><beginDate>garbage</beginDate><endDate>2027-03-01</endDate></date>
        </dates></schedule>
    """

    @Test func senateXMLParsesSortsAndToleratesBadRows() throws {
        let parsed = try #require(SenateScheduleXML.parse(Data(Self.senateXML.utf8)))
        #expect(parsed.year == 2027)
        #expect(parsed.recesses == [
            .init(start: Day(2027, 1, 18), end: Day(2027, 1, 22)),
            .init(start: Day(2027, 2, 15), end: Day(2027, 2, 19)),
            .init(start: Day(2027, 6, 18), end: Day(2027, 6, 18)),   // one-day entry, no end date
        ])
        // The HTML a not-yet-published year redirects to isn't a schedule.
        #expect(SenateScheduleXML.parse(Data("<!DOCTYPE html><html><body>Not found</body></html>".utf8)) == nil)
    }

    @Test func liveSenateScheduleExtendsPastTheCuratedYearAndOverridesIt() throws {
        let parsed = try #require(SenateScheduleXML.parse(Data(Self.senateXML.utf8)))
        var live = CongressCalendarLive()
        live.senateRecessesByYear[2027] = parsed.recesses

        // 2027 is unknown without the overlay, answered with it.
        #expect(CongressCalendarDirectory.status(of: .senate, on: Day(2027, 1, 20)) == .unknown)
        #expect(CongressCalendarDirectory.status(of: .senate, on: Day(2027, 1, 20), live: live)
                == .recess(through: Day(2027, 1, 22), returns: Day(2027, 1, 25)))
        #expect(CongressCalendarDirectory.status(of: .senate, on: Day(2027, 3, 3), live: live) == .legislativePeriod)

        // A revised 2026 schedule replaces the curated one for that year.
        live.senateRecessesByYear[2026] = [.init(start: Day(2026, 9, 18), end: Day(2026, 9, 18))]
        #expect(CongressCalendarDirectory.status(of: .senate, on: Day(2026, 9, 18), live: live)
                == .recess(through: Day(2026, 9, 18), returns: Day(2026, 9, 21)))
    }

    private func houseHTML(month: String, year: Int, days: ClosedRange<Int>, away: Set<Int>) -> String {
        days.map { day in
            let cls = away.contains(day) ? "district-work" : ""
            return "<td class=\"\(cls)\"><span aria-hidden=\"true\">\(day)</span>\n   <span class=\"screen-reader-text\">\(month) \(day), \(year)</span></td>"
        }.joined()
    }

    @Test func houseGovFallbackCoversDatesTheCuratedCalendarDoesNot() throws {
        // February 2027: district work Feb 15–19; the page covers Feb 1–28.
        let html = houseHTML(month: "February", year: 2027, days: 1...28, away: [15, 16, 17, 18, 19])
        let parsed = try #require(HouseCalendarHTML.parse(html))
        #expect(parsed.from == Day(2027, 2, 1) && parsed.through == Day(2027, 2, 28))
        #expect(parsed.away.count == 5)

        var live = CongressCalendarLive()
        live.houseAwayDays = parsed.away
        live.houseCoveredFrom = parsed.from
        live.houseCoveredThrough = parsed.through

        #expect(CongressCalendarDirectory.status(of: .house, on: Day(2027, 2, 17), live: live)
                == .recess(through: Day(2027, 2, 19), returns: Day(2027, 2, 22)))
        #expect(CongressCalendarDirectory.status(of: .house, on: Day(2027, 2, 3), live: live) == .legislativePeriod)
        // Outside what the page covered: still unknown.
        #expect(CongressCalendarDirectory.status(of: .house, on: Day(2027, 4, 1), live: live) == .unknown)
    }

    /// house.gov marks weekdays only; the Saturday between two district-work
    /// weeks is still recess, and the weekend before an ordinary week isn't.
    @Test func weekendsInsideALiveHouseRecessAreRecess() throws {
        let html = houseHTML(month: "February", year: 2027, days: 1...28, away: Set(15...19).union(22...26))
        let parsed = try #require(HouseCalendarHTML.parse(html))
        var live = CongressCalendarLive()
        live.houseAwayDays = parsed.away.filter { !$0.isWeekend }
        live.houseCoveredFrom = parsed.from
        live.houseCoveredThrough = parsed.through

        // Saturday Feb 20 sits between the two weeks; the House is out through Feb 26.
        #expect(CongressCalendarDirectory.status(of: .house, on: Day(2027, 2, 20), live: live)
                == .recess(through: Day(2027, 2, 26), returns: nil))
        // Saturday Feb 6 precedes a normal week.
        #expect(CongressCalendarDirectory.status(of: .house, on: Day(2027, 2, 6), live: live) == .legislativePeriod)
    }

    @Test func houseRecessRunningOffThePageHasNoReturnDate() throws {
        let html = houseHTML(month: "March", year: 2027, days: 1...31, away: Set(22...31))
        let parsed = try #require(HouseCalendarHTML.parse(html))
        var live = CongressCalendarLive()
        live.houseAwayDays = parsed.away
        live.houseCoveredFrom = parsed.from
        live.houseCoveredThrough = parsed.through
        #expect(CongressCalendarDirectory.status(of: .house, on: Day(2027, 3, 24), live: live)
                == .recess(through: Day(2027, 3, 31), returns: nil))
    }

    @Test func curatedHouseCalendarWinsInsideItsWindow() {
        // house.gov disagreed about Oct 1, 2026; the Majority Leader's calendar stands.
        var live = CongressCalendarLive()
        live.houseAwayDays = [Day(2026, 10, 1)]
        live.houseCoveredFrom = Day(2026, 8, 1)
        live.houseCoveredThrough = Day(2026, 10, 31)
        #expect(CongressCalendarDirectory.status(of: .house, on: Day(2026, 10, 1), live: live) == .legislativePeriod)
    }

    @Test func aPageThatIsNotTheCalendarIsRejected() {
        #expect(HouseCalendarHTML.parse("<html><body>Maintenance</body></html>") == nil)
    }

    /// The curated calendar covers 2026. After that the Senate side updates
    /// itself from senate.gov's XML and the House side falls back to house.gov,
    /// so nothing breaks — but the House fallback only sees a month or two
    /// ahead and can't tell a Friday from a session day. This fails once 2026
    /// is over as a nudge to transcribe the Majority Leader's new calendar.
    @Test func curatedHouseCalendarStillCoversToday() {
        let today = Day(date: Date())
        #expect(
            today <= CongressCalendarDirectory.houseVerifiedThrough,
            "The curated House calendar has run out; the app is on its house.gov fallback. Transcribe the Majority Leader's new calendar into CongressCalendarDirectory.houseSessionDays and bump lastVerified."
        )
    }
}
