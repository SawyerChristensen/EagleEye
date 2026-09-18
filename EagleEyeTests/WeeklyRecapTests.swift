//
//  WeeklyRecapTests.swift
//  EagleEyeTests
//
//  Pins the weekly recap's deterministic parts: the next Sunday-6pm delivery
//  (strictly in the future, in the supplied calendar), the seven-day window,
//  what counts (laws and chamber passages inside the window; not failed bills,
//  committee churn, or anything older), per-member vote de-duplication, and
//  the body text including the empty and singular cases.
//

import Testing
import Foundation
@testable import Politica

struct WeeklyRecapTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func bill(_ status: BillStatus, on day: Date, failed: Chamber? = nil) -> Bill {
        Bill(title: "Bill", summary: "", chamber: .house, status: status, latestActionDate: day, failedChamber: failed, congress: 119, billType: "HR", billNumber: UUID().uuidString)
    }

    private func member(_ name: String, votes: [VoteRecord]) -> Representative {
        Representative(name: name, party: .democrat, office: .representative, state: "OR", officeLatitude: 0, officeLongitude: 0, keyVotes: votes)
    }

    private func vote(_ number: String, on day: Date) -> VoteRecord {
        VoteRecord(billTitle: "Bill \(number)", position: .yea, date: day, question: "On Passage", congress: 119, type: "HR", number: number)
    }

    // MARK: - Delivery

    @Test func nextDeliveryIsTheComingSundayAtSix() {
        // Friday 2026-09-18 → Sunday 2026-09-20 18:00.
        let delivery = WeeklyRecap.nextDelivery(after: date(2026, 9, 18), calendar: calendar)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .weekday], from: delivery)
        #expect(parts.month == 9 && parts.day == 20 && parts.hour == 18 && parts.weekday == 1)
    }

    @Test func deliveryIsStrictlyInTheFuture() {
        // Sunday 7pm has missed this week's slot; the next one is a week out.
        let lateSunday = date(2026, 9, 20, 19)
        let delivery = WeeklyRecap.nextDelivery(after: lateSunday, calendar: calendar)
        #expect(delivery > lateSunday)
        #expect(calendar.component(.day, from: delivery) == 27)
        // Sunday noon still has today's slot ahead of it.
        let sameDay = WeeklyRecap.nextDelivery(after: date(2026, 9, 20, 12), calendar: calendar)
        #expect(calendar.component(.day, from: sameDay) == 20)
    }

    @Test func windowIsTheSevenDaysBeforeDelivery() {
        let delivery = date(2026, 9, 20, 18)
        let window = WeeklyRecap.window(endingAt: delivery)
        #expect(window.end == delivery)
        #expect(window.duration == 7 * 86_400)
    }

    // MARK: - Content

    @Test func countsOnlyThisWeeksMilestones() {
        let window = WeeklyRecap.window(endingAt: date(2026, 9, 20, 18))
        let bills = [
            bill(.enacted, on: date(2026, 9, 15)),
            bill(.passedHouse, on: date(2026, 9, 16)),
            bill(.passedSenate, on: date(2026, 9, 17)),
            bill(.toPresident, on: date(2026, 9, 17)),
            bill(.inCommittee, on: date(2026, 9, 17)),              // churn
            bill(.passedHouse, on: date(2026, 9, 16), failed: .senate), // defeated
            bill(.enacted, on: date(2026, 9, 1)),                   // before the window
        ]
        let recap = WeeklyRecap.content(bills: bills, representatives: [], window: window)
        #expect(recap.lawsEnacted == 1)
        #expect(recap.billsAdvanced == 3)
        #expect(recap.representativeVotes == 0)
    }

    @Test func votesAreCountedPerMemberAndDeduplicated() {
        let window = WeeklyRecap.window(endingAt: date(2026, 9, 20, 18))
        let inWindow = date(2026, 9, 16)
        let a = member("A", votes: [vote("1", on: inWindow), vote("1", on: inWindow), vote("2", on: inWindow), vote("3", on: date(2026, 8, 1))])
        let b = member("B", votes: [vote("1", on: inWindow)])
        let recap = WeeklyRecap.content(bills: [], representatives: [a, b], window: window)
        // A: bills 1 (once) and 2; B: bill 1. The August vote is out of range.
        #expect(recap.representativeVotes == 3)
    }

    // MARK: - Body

    @Test func bodyListsOnlyWhatHappened() {
        #expect(WeeklyRecapContent(billsAdvanced: 0, lawsEnacted: 0, representativeVotes: 0).isEmpty)
        #expect(WeeklyRecapContent(billsAdvanced: 0, lawsEnacted: 0, representativeVotes: 0).body.isEmpty)

        let full = WeeklyRecapContent(billsAdvanced: 4, lawsEnacted: 2, representativeVotes: 7).body
        #expect(full == "2 bills became law. 4 bills passed a chamber. Your representatives cast 7 votes.")

        let singular = WeeklyRecapContent(billsAdvanced: 1, lawsEnacted: 1, representativeVotes: 1).body
        #expect(singular == "1 bill became law. 1 bill passed a chamber. Your representatives cast 1 vote.")

        #expect(WeeklyRecapContent(billsAdvanced: 3, lawsEnacted: 0, representativeVotes: 0).body == "3 bills passed a chamber.")
    }
}
