//
//  BillTimelineTests.swift
//  EagleEyeTests
//
//  Pins `BillTimeline.make(from:)` against the shape of Congress.gov's real
//  actions feed (modeled on H.R. 5334, 119th): Library of Congress summaries
//  become the milestones, exact repeats collapse, undated/blank entries drop,
//  same-day steps keep the feed's order, and action types map to kinds.
//

import Testing
import Foundation
@testable import Politica

struct BillTimelineTests {

    private func action(_ date: String?, _ text: String?, type: String? = "Floor", source: String? = "House floor actions") -> BillActionsResponse.Action {
        BillActionsResponse.Action(text: text, actionDate: date, type: type, sourceSystem: .init(name: source))
    }

    private let loc = BillTimeline.libraryOfCongress

    @Test func libraryOfCongressEntriesBecomeTheMilestones() {
        let timeline = BillTimeline.make(from: [
            action("2026-09-17", "Presented to President."),
            action("2026-09-17", "Presented to President.", type: "President", source: loc),
            action("2026-04-27", "DEBATE - The House proceeded with forty minutes of debate."),
            action("2026-04-27", "Passed/agreed to in House: On motion to suspend the rules.", source: loc),
            action("2025-09-11", "Introduced in House", type: "IntroReferral", source: loc),
        ])
        #expect(timeline.milestones.map(\.text) == [
            "Presented to President.",
            "Passed/agreed to in House: On motion to suspend the rules.",
            "Introduced in House",
        ])
        #expect(timeline.allActions.count == 5)
        #expect(timeline.headline == timeline.milestones)
    }

    @Test func exactRepeatsCollapse() {
        // The real feed lists "Introduced in House" twice from the same source.
        let timeline = BillTimeline.make(from: [
            action("2025-09-11", "Introduced in House", type: "IntroReferral", source: loc),
            action("2025-09-11", "Introduced in House", type: "IntroReferral", source: loc),
        ])
        #expect(timeline.milestones.count == 1)
    }

    @Test func undatedAndBlankEntriesAreDropped() {
        let timeline = BillTimeline.make(from: [
            action(nil, "No date"),
            action("not-a-date", "Bad date"),
            action("2026-01-02", "   "),
            action("2026-01-02", nil),
            action("2026-01-02", "Kept"),
        ])
        #expect(timeline.allActions.map(\.text) == ["Kept"])
    }

    @Test func newestFirstWithFeedOrderKeptWithinADay() {
        let timeline = BillTimeline.make(from: [
            action("2026-04-27", "third step that day"),
            action("2026-09-16", "latest"),
            action("2026-04-27", "second step that day"),
            action("2026-04-27", "first step that day"),
        ])
        #expect(timeline.allActions.map(\.text) == [
            "latest", "third step that day", "second step that day", "first step that day",
        ])
    }

    @Test func headlineFallsBackToTheRawRecordWithoutMilestones() {
        let timeline = BillTimeline.make(from: [action("2026-01-02", "Received in the Senate.", source: "Senate")])
        #expect(timeline.milestones.isEmpty)
        #expect(timeline.headline.map(\.text) == ["Received in the Senate."])
        #expect(BillTimeline.make(from: []).isEmpty)
    }

    @Test func actionTypesMapToKinds() {
        #expect(BillAction.Kind(type: "IntroReferral") == .introduced)
        #expect(BillAction.Kind(type: "Committee") == .committee)
        #expect(BillAction.Kind(type: "Calendars") == .calendar)
        #expect(BillAction.Kind(type: "Floor") == .floor)
        #expect(BillAction.Kind(type: "ResolvingDifferences") == .resolvingDifferences)
        #expect(BillAction.Kind(type: "NotUsed") == .resolvingDifferences)
        #expect(BillAction.Kind(type: "President") == .president)
        #expect(BillAction.Kind(type: "BecameLaw") == .becameLaw)
        #expect(BillAction.Kind(type: "Veto") == .veto)
        #expect(BillAction.Kind(type: nil) == .other)
    }

    @Test func datesDisplayAsTheCalendarDayTheyName() throws {
        let timeline = BillTimeline.make(from: [action("2026-09-17", "Presented to President.")])
        let date = try #require(timeline.allActions.first?.date)
        let shown = Calendar.current.dateComponents([.year, .month, .day], from: date)
        #expect(shown.year == 2026 && shown.month == 9 && shown.day == 17)
    }
}
