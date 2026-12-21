//
//  CongressTermTests.swift
//  EagleEyeTests
//
//  Pins the clock that decides which Congress the app reads: a new one convenes
//  at noon Eastern on January 3 of every odd year, and for its first two months
//  the previous one is read alongside it.
//

import Testing
import Foundation
@testable import Politica

struct CongressTermTests {

    private func eastern(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        CongressCalendarDirectory.easternCalendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        )!
    }

    @Test func aCongressRunsFromNoonOnJanuaryThirdOfOddYears() {
        #expect(CongressService.congress(on: eastern(2025, 1, 3)) == 119)
        #expect(CongressService.congress(on: eastern(2026, 12, 20)) == 119)
        #expect(CongressService.congress(on: eastern(2027, 1, 1)) == 119)
        #expect(CongressService.congress(on: eastern(2027, 1, 3, 11, 59)) == 119)
        #expect(CongressService.congress(on: eastern(2027, 1, 3)) == 120)
        #expect(CongressService.congress(on: eastern(2028, 1, 3)) == 120)
        #expect(CongressService.congress(on: eastern(2029, 1, 3)) == 121)
    }

    @Test func firstYearMatchesTheTerm() {
        #expect(CongressService.firstYear(ofCongress: 119) == 2025)
        #expect(CongressService.firstYear(ofCongress: 120) == 2027)
    }

    @Test func thePreviousCongressIsReadOnlyWhileTheNewOneSettlesIn() {
        #expect(CongressService.recentCongresses(on: eastern(2026, 12, 20)) == [119])
        #expect(CongressService.recentCongresses(on: eastern(2027, 1, 3)) == [120, 119])
        #expect(CongressService.recentCongresses(on: eastern(2027, 2, 20)) == [120, 119])
        #expect(CongressService.recentCongresses(on: eastern(2027, 3, 15)) == [120])
    }
}
