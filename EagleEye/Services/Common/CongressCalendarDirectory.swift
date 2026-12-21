//
//  CongressCalendarDirectory.swift
//  EagleEye
//
//  When each chamber of Congress is scheduled to be away, so the home feed can
//  say "the House is in recess until …" instead of just going quiet. There is
//  no API for the congressional calendar — each chamber's leadership publishes
//  a schedule — so this is a hand-curated snapshot in the mould of
//  `ElectionDirectory`, with two rules that keep it honest:
//
//    • Every period below was read from an official page (sources on each
//      chamber's entry). Nothing is inferred, even where the pattern is obvious.
//    • Each chamber has a `verifiedThrough` date. Past it the directory answers
//      `.unknown` and the UI says nothing at all, rather than implying "in
//      session" just because no recess is listed.
//
//  "Recess" here means what the chambers' own calendars call a State Work
//  Period (Senate) or District Work Period (House), plus the holiday closures
//  listed alongside them. A day outside those periods is a scheduled
//  legislative day in the sense that the chamber *may* meet; neither chamber
//  sits every such day (Fridays especially), so the UI never claims "in session
//  today" — only "in recess" or nothing.
//

import Foundation

enum CongressCalendarDirectory {
    /// When the periods below were last checked against the official pages.
    /// `CuratedDirectoryFreshnessTests`-style guard: see `CongressCalendarTests`.
    static let lastVerified = CalendarDay(2026, 9, 18)

    /// A calendar day in Washington, D.C., as a sortable value. Congress keeps
    /// Eastern time, so "is the House in recess today" is asked in that zone
    /// wherever the phone is.
    struct CalendarDay: Comparable, Hashable, Codable {
        let year: Int, month: Int, day: Int

        init(_ year: Int, _ month: Int, _ day: Int) {
            self.year = year; self.month = month; self.day = day
        }

        init(date: Date) {
            let parts = CongressCalendarDirectory.easternCalendar.dateComponents([.year, .month, .day], from: date)
            self.init(parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }

        private var sortKey: Int { year * 10_000 + month * 100 + day }
        static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool { lhs.sortKey < rhs.sortKey }

        /// Noon Eastern on this day — safe to format in any time zone without
        /// slipping to the neighbouring date.
        var date: Date {
            CongressCalendarDirectory.easternCalendar.date(
                from: DateComponents(year: year, month: month, day: day, hour: 12)
            ) ?? Date()
        }

        func adding(days: Int) -> CalendarDay {
            let shifted = CongressCalendarDirectory.easternCalendar.date(byAdding: .day, value: days, to: date) ?? date
            return CalendarDay(date: shifted)
        }

        var isWeekend: Bool {
            let weekday = CongressCalendarDirectory.easternCalendar.component(.weekday, from: date)
            return weekday == 1 || weekday == 7
        }
    }

    /// One scheduled stretch away, first and last day inclusive.
    struct Recess: Hashable, Codable {
        let start: CalendarDay
        let end: CalendarDay

        func contains(_ day: CalendarDay) -> Bool { start <= day && day <= end }
    }

    static let easternCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        return calendar
    }()

    // MARK: - Senate
    //
    // Source: "Tentative 2026 Legislative Schedule, 119th Congress, 2nd Session",
    // https://www.senate.gov/legislative/2026_schedule.htm — the Senate's own
    // list of "expected non-legislative periods". Transcribed in full; the
    // Senate marks it tentative, so re-check it when `lastVerified` ages.
    static let senateRecesses: [Recess] = [
        Recess(start: CalendarDay(2026, 1, 1), end: CalendarDay(2026, 1, 2)),
        Recess(start: CalendarDay(2026, 1, 19), end: CalendarDay(2026, 1, 23)),
        Recess(start: CalendarDay(2026, 2, 16), end: CalendarDay(2026, 2, 20)),
        Recess(start: CalendarDay(2026, 3, 30), end: CalendarDay(2026, 4, 10)),
        Recess(start: CalendarDay(2026, 5, 4), end: CalendarDay(2026, 5, 8)),
        Recess(start: CalendarDay(2026, 5, 25), end: CalendarDay(2026, 5, 29)),
        Recess(start: CalendarDay(2026, 6, 19), end: CalendarDay(2026, 6, 19)),
        Recess(start: CalendarDay(2026, 6, 29), end: CalendarDay(2026, 7, 10)),
        Recess(start: CalendarDay(2026, 8, 10), end: CalendarDay(2026, 9, 11)),
        Recess(start: CalendarDay(2026, 9, 21), end: CalendarDay(2026, 9, 21)),
        Recess(start: CalendarDay(2026, 10, 5), end: CalendarDay(2026, 11, 6)),
        Recess(start: CalendarDay(2026, 11, 11), end: CalendarDay(2026, 11, 13)),
        Recess(start: CalendarDay(2026, 11, 23), end: CalendarDay(2026, 11, 27)),
        Recess(start: CalendarDay(2026, 12, 21), end: CalendarDay(2026, 12, 31)),
    ]
    /// The Senate schedule covers the whole 2026 session.
    static let senateVerifiedThrough = CalendarDay(2026, 12, 31)

    // MARK: - House
    //
    // Source: the House Majority Leader's 2026 calendar, "UPDATED Sep 16 2026"
    // (https://www.majorityleader.gov/house-legislative-calendar-2026/ → Full
    // Calendar PDF). It colors every day "House in Session" or "District Work
    // Week"; the in-session days from mid-September to the end of the session
    // are transcribed below. Unlike the Senate's list of absences, this is a
    // list of the days the House *does* meet.
    //
    // One known disagreement: https://www.house.gov/legislative-activity (read
    // the same day) marks Oct 1 as district work, where this calendar marks it
    // in session. The Majority Leader sets the floor schedule and this edition
    // is the newer of the two, so it wins.
    //
    // Nothing is listed after Dec 17: the rest of December is district work and
    // the 120th Congress convenes in January 2027, outside this calendar.
    static let houseSessionDays: [CalendarDay] = [
        CalendarDay(2026, 9, 14), CalendarDay(2026, 9, 15), CalendarDay(2026, 9, 16),
        CalendarDay(2026, 10, 1),
        CalendarDay(2026, 11, 9), CalendarDay(2026, 11, 10), CalendarDay(2026, 11, 11), CalendarDay(2026, 11, 12),
        CalendarDay(2026, 11, 17), CalendarDay(2026, 11, 18), CalendarDay(2026, 11, 19), CalendarDay(2026, 11, 20),
        CalendarDay(2026, 11, 30),
        CalendarDay(2026, 12, 1), CalendarDay(2026, 12, 2), CalendarDay(2026, 12, 3),
        CalendarDay(2026, 12, 8), CalendarDay(2026, 12, 9), CalendarDay(2026, 12, 10), CalendarDay(2026, 12, 11),
        CalendarDay(2026, 12, 14), CalendarDay(2026, 12, 15), CalendarDay(2026, 12, 16), CalendarDay(2026, 12, 17),
    ]
    /// The House list starts here; earlier days are `.unknown`, not "recess".
    static let houseVerifiedFrom = CalendarDay(2026, 9, 14)
    static let houseVerifiedThrough = CalendarDay(2026, 12, 31)

    /// A gap between House session days of at most this many days is an
    /// ordinary weekend (the House rarely sits Fridays or Mondays), not a recess.
    static let ordinaryGapDays = 3

    // MARK: - Lookup

    enum Status: Equatable {
        /// In a scheduled recess. `returns` is the first weekday after it that
        /// isn't itself in a recess — `nil` when that day lies past what has
        /// been verified, i.e. the return date isn't known.
        case recess(through: CalendarDay, returns: CalendarDay?)
        /// Not in a listed recess; the chamber may meet.
        case legislativePeriod
        /// Outside the verified window — say nothing.
        case unknown
    }

    /// `live` is the auto-refreshed overlay (see `CongressCalendarLive`); it
    /// defaults to whatever was last cached on-device.
    static func status(
        of chamber: Chamber,
        on date: Date = Date(),
        live: CongressCalendarLive? = CongressCalendarLiveStore.cached()
    ) -> Status {
        status(of: chamber, on: CalendarDay(date: date), live: live)
    }

    /// The House's status, corrected by its own floor schedule. The Clerk
    /// publishes one only for a week the House meets, and the House adds
    /// sessions after its calendars are drawn up: it voted on December 21,
    /// 2026, a week both house.gov's calendar and the one above had marked as
    /// district work. A schedule for the week wins.
    static func houseStatus(
        on date: Date = Date(),
        live: CongressCalendarLive? = CongressCalendarLiveStore.cached(),
        floorSchedule: HouseFloorSchedule?
    ) -> Status {
        if let floorSchedule, !floorSchedule.isEmpty,
           HouseFloorService.monday(ofWeekContaining: floorSchedule.weekOf) == HouseFloorService.monday(ofWeekContaining: date) {
            return .legislativePeriod
        }
        return status(of: .house, on: date, live: live)
    }

    static func status(of chamber: Chamber, on day: CalendarDay, live: CongressCalendarLive? = nil) -> Status {
        switch chamber {
        case .senate: senateStatus(on: day, live: live)
        case .house: houseStatus(on: day, live: live)
        }
    }

    /// The Senate publishes its absences, so: in a listed period → recess. The
    /// live XML for the year wins over the curated list when there is one.
    private static func senateStatus(on day: CalendarDay, live: CongressCalendarLive?) -> Status {
        let periods: [Recess]
        if let fetched = live?.senateRecessesByYear[day.year], !fetched.isEmpty {
            periods = fetched
        } else if day.year == 2026 {
            periods = senateRecesses
        } else {
            return .unknown
        }
        // A year's schedule says nothing about the next year, so it is the horizon.
        let horizon = CalendarDay(day.year, 12, 31)
        guard let current = periods.first(where: { $0.contains(day) }) else { return .legislativePeriod }

        // Walk forward to the first weekday that isn't in any listed recess.
        // Back-to-back periods (and the weekend between them) chain together.
        var candidate = current.end.adding(days: 1)
        var lastAwayDay = current.end
        while candidate <= horizon {
            if let next = periods.first(where: { $0.contains(candidate) }) {
                lastAwayDay = next.end
                candidate = next.end.adding(days: 1)
            } else if candidate.isWeekend {
                candidate = candidate.adding(days: 1)
            } else {
                return .recess(through: lastAwayDay, returns: candidate)
            }
        }
        return .recess(through: lastAwayDay, returns: nil)
    }

    /// The House publishes the days it meets, so: a session day, or an ordinary
    /// weekend-sized gap before the next one → legislative period; a longer gap
    /// → recess until that next session day. Outside the curated window, the
    /// live house.gov calendar (district-work days) takes over if it covers the day.
    private static func houseStatus(on day: CalendarDay, live: CongressCalendarLive?) -> Status {
        guard day >= houseVerifiedFrom, day <= houseVerifiedThrough else {
            return liveHouseStatus(on: day, live: live)
        }
        if houseSessionDays.contains(day) { return .legislativePeriod }
        guard let next = houseSessionDays.first(where: { $0 > day }) else {
            return .recess(through: houseVerifiedThrough, returns: nil)
        }
        let gap = easternCalendar.dateComponents([.day], from: day.date, to: next.date).day ?? 0
        return gap <= ordinaryGapDays
            ? .legislativePeriod
            : .recess(through: next.adding(days: -1), returns: next)
    }

    private static func liveHouseStatus(on day: CalendarDay, live: CongressCalendarLive?) -> Status {
        guard let live, let from = live.houseCoveredFrom, let through = live.houseCoveredThrough,
              day >= from, day <= through else { return .unknown }
        // house.gov marks weekdays only, so a Saturday inside a two-week recess
        // isn't in the set. Judge a weekend by the weekday that follows it.
        if day.isWeekend, !live.houseAwayDays.contains(day) {
            var next = day.adding(days: 1)
            while next.isWeekend, next <= through { next = next.adding(days: 1) }
            guard next <= through, live.houseAwayDays.contains(next) else { return .legislativePeriod }
            return liveHouseStatus(on: next, live: live)
        }
        guard live.houseAwayDays.contains(day) else { return .legislativePeriod }

        // Extend across consecutive away days and the weekends between them.
        var lastAway = day
        var candidate = day.adding(days: 1)
        while candidate <= through {
            if live.houseAwayDays.contains(candidate) {
                lastAway = candidate
            } else if !candidate.isWeekend {
                return .recess(through: lastAway, returns: candidate)
            }
            candidate = candidate.adding(days: 1)
        }
        // The page ran out before the recess did: the return date isn't known.
        return .recess(through: lastAway, returns: nil)
    }
}
