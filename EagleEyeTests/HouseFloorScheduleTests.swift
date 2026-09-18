//
//  HouseFloorScheduleTests.swift
//  EagleEyeTests
//
//  Pins the House floor-schedule feed handling against the Clerk's real XML
//  shape (week of 2026-09-14): categories and items in feed order, hard-wrapped
//  titles collapsed, removed items dropped, http links upgraded, measure labels
//  resolved to Congress.gov identifiers — including "Senate amendments to …" —
//  and the HTML page served (HTTP 200) for a week with no schedule rejected.
//  Also the Monday/URL math, in Eastern time.
//

import Testing
import Foundation
@testable import Politica

struct HouseFloorScheduleTests {

    private static let xml = """
    <floorschedule congress-num="119" week-date="2026-09-14" update-date="2026-09-15T11:20:08.180">
      <current-status>R</current-status>
      <category type="Items that may be considered under suspension of the rules" sort-order="1">
        <floor-items>
          <floor-item id="409734" add-date="2026-09-08T13:06:15.623" remove-date="" sort-order="1">
            <legis-num>S. 283 </legis-num>
            <floor-text>Illegal Red Snapper
    and Tuna Enforcement Act, as amended</floor-text>
            <files><file doc-url="http://docs.house.gov/billsthisweek/20260914/S283_SUS_xml.pdf" doc-type="PDF" /></files>
          </floor-item>
          <floor-item id="409735" remove-date="2026-09-10T09:00:00.000" sort-order="2">
            <legis-num>H.R. 999</legis-num>
            <floor-text>Pulled From The Schedule Act</floor-text>
          </floor-item>
        </floor-items>
      </category>
      <category type="Items that may be considered pursuant to a rule" sort-order="2">
        <floor-items>
          <floor-item id="409800" remove-date="" sort-order="1">
            <legis-num>Senate amendments to H.R. 5334</legis-num>
            <floor-text>Lindsey O. Graham Sanctioning Russia and Iran Act of 2026</floor-text>
          </floor-item>
          <floor-item id="409801" remove-date="" sort-order="2">
            <legis-num>H. Con. Res. 93</legis-num>
            <floor-text>Directing the President to remove forces</floor-text>
          </floor-item>
        </floor-items>
      </category>
      <category type="An empty heading" sort-order="3"><floor-items></floor-items></category>
    </floorschedule>
    """

    @Test func parsesCategoriesItemsAndMetadata() throws {
        let schedule = try #require(HouseFloorScheduleParser.parse(Data(Self.xml.utf8)))
        #expect(schedule.categories.map(\.name) == [
            "Items that may be considered under suspension of the rules",
            "Items that may be considered pursuant to a rule",
        ])                                              // the empty heading is dropped
        #expect(schedule.itemCount == 3)                // the removed item is dropped
        #expect(schedule.lastUpdated != nil)

        var eastern = Calendar(identifier: .gregorian)
        eastern.timeZone = TimeZone(identifier: "America/New_York")!
        let week = eastern.dateComponents([.year, .month, .day], from: schedule.weekOf)
        #expect(week.year == 2026 && week.month == 9 && week.day == 14)
        // …and still the 14th when read on the West Coast or in Hawaii.
        for zone in ["America/Los_Angeles", "Pacific/Honolulu"] {
            var local = Calendar(identifier: .gregorian)
            local.timeZone = TimeZone(identifier: zone)!
            #expect(local.component(.day, from: schedule.weekOf) == 14)
        }

        let first = try #require(schedule.categories.first?.items.first)
        #expect(first.label == "S. 283")
        #expect(first.title == "Illegal Red Snapper and Tuna Enforcement Act, as amended")
        #expect(first.textURL?.absoluteString == "https://docs.house.gov/billsthisweek/20260914/S283_SUS_xml.pdf")
        #expect(first.reference?.congress == 119)
        #expect(first.reference?.type == "S")
        #expect(first.reference?.number == "283")
    }

    @Test func senateAmendmentsResolveToTheUnderlyingBill() throws {
        let schedule = try #require(HouseFloorScheduleParser.parse(Data(Self.xml.utf8)))
        let item = try #require(schedule.categories.last?.items.first)
        #expect(item.reference?.type == "HR")
        #expect(item.reference?.number == "5334")
    }

    @Test func measureLabelsMapToCongressGovTypes() {
        func parsed(_ label: String) -> String? { HouseFloorMeasure.parse(label).map { "\($0.type) \($0.number)" } }
        #expect(parsed("H.R. 309") == "HR 309")
        #expect(parsed("S. 283 ") == "S 283")
        #expect(parsed("H. Res. 1530") == "HRES 1530")
        #expect(parsed("H.J. Res. 210") == "HJRES 210")
        #expect(parsed("H. Con. Res. 93") == "HCONRES 93")
        #expect(parsed("S.J. Res. 12") == "SJRES 12")
        #expect(parsed("S. Con. Res. 4") == "SCONRES 4")
        #expect(parsed("Senate amendments to H.R. 5334") == "HR 5334")
        #expect(parsed("Motion to go to conference") == nil)
    }

    @Test func theNoScheduleHTMLPageIsRejected() {
        let html = "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.0 Transitional//EN\"><HTML><HEAD></HEAD><BODY>Bills This Week</BODY></HTML>"
        #expect(HouseFloorScheduleParser.parse(Data(html.utf8)) == nil)
        #expect(HouseFloorScheduleParser.parse(Data()) == nil)
    }

    @Test func weekIsKeyedByItsEasternMonday() throws {
        var eastern = Calendar(identifier: .gregorian)
        eastern.timeZone = TimeZone(identifier: "America/New_York")!
        let friday = try #require(eastern.date(from: DateComponents(year: 2026, month: 9, day: 18, hour: 9)))
        let sunday = try #require(eastern.date(from: DateComponents(year: 2026, month: 9, day: 20, hour: 23)))
        let monday = try #require(eastern.date(from: DateComponents(year: 2026, month: 9, day: 21, hour: 0, minute: 5)))

        #expect(HouseFloorService.url(forWeekOf: HouseFloorService.monday(ofWeekContaining: friday))?.absoluteString
                == "https://docs.house.gov/floor/Download.aspx?file=/billsthisweek/20260914/20260914.xml")
        // Sunday still belongs to the week that began the previous Monday.
        #expect(HouseFloorService.url(forWeekOf: HouseFloorService.monday(ofWeekContaining: sunday))?.absoluteString.contains("20260914") == true)
        #expect(HouseFloorService.url(forWeekOf: HouseFloorService.monday(ofWeekContaining: monday))?.absoluteString.contains("20260921") == true)
    }
}
