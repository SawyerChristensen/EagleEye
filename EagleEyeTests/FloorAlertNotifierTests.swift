//
//  FloorAlertNotifierTests.swift
//  EagleEyeTests
//
//  Pins "coming to a vote this week": only tracked bills alert, once per
//  scheduled week (across instances too), a measure listed twice alerts once,
//  matching ignores measure-type casing and sees through "Senate amendments
//  to …", nothing fires once the House has left or with nothing tracked, and
//  the Saved-bills switch silences it without replaying later.
//

import Testing
import Foundation
@testable import Politica

@MainActor
struct FloorAlertNotifierTests {

    private final class Outbox { var posts: [(title: String, body: String)] = [] }

    private func freshDefaults() -> UserDefaults {
        let name = "FloorAlertNotifierTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func item(_ label: String, _ title: String) -> HouseFloorItem {
        let measure = HouseFloorMeasure.parse(label)
        return HouseFloorItem(
            id: UUID().uuidString, label: label, title: title, textURL: nil,
            reference: measure.map { LegislationRef(congress: 119, type: $0.type, number: $0.number, title: title) }
        )
    }

    private func schedule(week: TimeInterval = 1_790_000_000, _ items: [HouseFloorItem]) -> HouseFloorSchedule {
        HouseFloorSchedule(weekOf: Date(timeIntervalSince1970: week), lastUpdated: nil,
                           categories: [HouseFloorCategory(name: "Suspensions", items: items)])
    }

    private func notifier(_ defaults: UserDefaults, _ outbox: Outbox) -> FloorAlertNotifier {
        FloorAlertNotifier(defaults: defaults) { title, body in outbox.posts.append((title, body)) }
    }

    @Test func onlyTrackedBillsAlertAndOnlyOncePerWeek() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let week = schedule([item("H.R. 309", "Officers Act"), item("H.R. 10326", "PROOF Act"), item("S. 283", "Snapper Act")])

        await notifier(defaults, outbox).check(schedule: week, trackedKeys: ["119-HR-10326"], isHouseAway: false)
        #expect(outbox.posts.count == 1)
        #expect(outbox.posts.first?.body == "H.R. 10326: PROOF Act")

        // Same week again — even from a new instance — stays quiet.
        await notifier(defaults, outbox).check(schedule: week, trackedKeys: ["119-HR-10326"], isHouseAway: false)
        #expect(outbox.posts.count == 1)

        // Back on the schedule a later week: that's news again.
        let later = schedule(week: 1_790_000_000 + 14 * 86_400, [item("H.R. 10326", "PROOF Act")])
        await notifier(defaults, outbox).check(schedule: later, trackedKeys: ["119-HR-10326"], isHouseAway: false)
        #expect(outbox.posts.count == 2)
    }

    @Test func aMeasureListedTwiceAlertsOnceAndCasingIsIgnored() async {
        let outbox = Outbox()
        let week = schedule([item("Senate amendments to H.R. 5334", "Sanctions Act"), item("H.R. 5334", "Sanctions Act")])
        await notifier(freshDefaults(), outbox).check(schedule: week, trackedKeys: ["119-hr-5334"], isHouseAway: false)
        #expect(outbox.posts.count == 1)
    }

    @Test func nothingFiresWhenTheHouseHasLeftOrNothingIsTracked() async {
        let outbox = Outbox()
        let week = schedule([item("H.R. 1", "One Act")])
        let subject = notifier(freshDefaults(), outbox)
        await subject.check(schedule: week, trackedKeys: ["119-HR-1"], isHouseAway: true)
        await subject.check(schedule: week, trackedKeys: [], isHouseAway: false)
        await subject.check(schedule: nil, trackedKeys: ["119-HR-1"], isHouseAway: false)
        #expect(outbox.posts.isEmpty)
        // …and having been skipped while away, it still alerts once that changes.
        await subject.check(schedule: week, trackedKeys: ["119-HR-1"], isHouseAway: false)
        #expect(outbox.posts.count == 1)
    }

    @Test func savedBillsSwitchSilencesWithoutReplaying() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let week = schedule([item("H.R. 1", "One Act")])
        NotificationCategory.savedBills.setEnabled(false, in: defaults)
        await notifier(defaults, outbox).check(schedule: week, trackedKeys: ["119-HR-1"], isHouseAway: false)
        NotificationCategory.savedBills.setEnabled(true, in: defaults)
        await notifier(defaults, outbox).check(schedule: week, trackedKeys: ["119-HR-1"], isHouseAway: false)
        #expect(outbox.posts.isEmpty)
    }

    /// The Clerk's file keeps listing a bill after its vote.
    @Test func billsTheHouseAlreadyActedOnAreNotAnnounced() async {
        let outbox = Outbox()
        let week = schedule([item("H.R. 1", "Passed Tuesday Act"), item("H.R. 2", "Still Ahead Act")])
        await notifier(freshDefaults(), outbox).check(
            schedule: week, trackedKeys: ["119-HR-1", "119-HR-2"], alreadyActedOn: ["119-hr-1"], isHouseAway: false
        )
        #expect(outbox.posts.map(\.body) == ["H.R. 2: Still Ahead Act"])
    }

    @Test func houseHasActedFollowsTheBillsStage() {
        func bill(_ status: BillStatus, failed: Chamber? = nil) -> Bill {
            Bill(title: "T", summary: "", chamber: .house, status: status, latestActionDate: Date(), failedChamber: failed, congress: 119, billType: "HR", billNumber: "1")
        }
        #expect(!bill(.introduced).houseHasActed)
        #expect(!bill(.inCommittee).houseHasActed)
        #expect(!bill(.passedSenate).houseHasActed)        // the House vote is still ahead
        #expect(bill(.passedHouse).houseHasActed)
        #expect(bill(.toPresident).houseHasActed)
        #expect(bill(.enacted).houseHasActed)
        #expect(bill(.inCommittee, failed: .house).houseHasActed)
        #expect(Bill.keysTheHouseHasActedOn(in: [bill(.passedHouse), bill(.introduced)]) == ["119-HR-1"])
    }

    @Test func itemsWithNoResolvableMeasureAreIgnored() async {
        let outbox = Outbox()
        let week = schedule([item("Motion to go to conference", "")])
        await notifier(freshDefaults(), outbox).check(schedule: week, trackedKeys: ["119-HR-1"], isHouseAway: false)
        #expect(outbox.posts.isEmpty)
    }
}
