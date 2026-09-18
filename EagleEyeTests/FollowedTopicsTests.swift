//
//  FollowedTopicsTests.swift
//  EagleEyeTests
//
//  Pins topic following: `FollowedTopicsStore` toggles, canonicalizes casing,
//  persists, and is readable without a live store (for the background refresh);
//  `TopicAlertNotifier` alerts only on real milestones in followed topics, never
//  on a bill's first sighting, never for a failed bill, never retroactively when
//  a topic is followed later, collapses bursts, and respects the Settings switch.
//

import Testing
import Foundation
@testable import Politica

@MainActor
struct FollowedTopicsTests {

    private final class Outbox { var posts: [(title: String, body: String)] = [] }

    private func freshDefaults() -> UserDefaults {
        let name = "FollowedTopicsTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func bill(_ number: String, _ status: BillStatus, topic: String = "Health", failed: Chamber? = nil) -> Bill {
        Bill(title: "Bill \(number) — H.R. \(number)", summary: "", chamber: .house, status: status, latestActionDate: Date(), topics: [topic], failedChamber: failed, congress: 119, billType: "HR", billNumber: number)
    }

    private func notifier(_ defaults: UserDefaults, _ outbox: Outbox) -> TopicAlertNotifier {
        TopicAlertNotifier(defaults: defaults) { title, body in outbox.posts.append((title, body)) }
    }

    // MARK: - Store

    @Test func storeTogglesCanonicalizesAndPersists() {
        let defaults = freshDefaults()
        let store = FollowedTopicsStore(defaults: defaults)
        store.toggle("health")                       // casing drift resolves to the canonical area
        #expect(store.isFollowing("Health"))
        #expect(store.topics == ["Health"])
        #expect(store.follows(bill("1", .introduced)))
        #expect(!store.follows(bill("2", .introduced, topic: "Taxation")))

        #expect(FollowedTopicsStore(defaults: defaults).isFollowing("Health"))
        #expect(FollowedTopicsStore.storedTopics(in: defaults) == ["Health"])

        store.toggle("Health")
        #expect(store.topics.isEmpty)
        #expect(FollowedTopicsStore.storedTopics(in: defaults).isEmpty)
    }

    @Test func unknownTopicsAreKeptVerbatim() {
        let store = FollowedTopicsStore(defaults: freshDefaults())
        store.toggle("Some Future Area")
        #expect(store.isFollowing("Some Future Area"))
    }

    // MARK: - Notifier

    @Test func milestoneInAFollowedTopicAlertsOnce() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        await subject.checkForMilestones(in: [bill("1", .inCommittee)], followedTopics: ["Health"])
        #expect(outbox.posts.isEmpty)                // first sighting only records

        await subject.checkForMilestones(in: [bill("1", .passedHouse)], followedTopics: ["Health"])
        #expect(outbox.posts.count == 1)
        #expect(outbox.posts.first?.title == "Health: Passed House")
        #expect(outbox.posts.first?.body == "Bill 1")

        await subject.checkForMilestones(in: [bill("1", .passedHouse)], followedTopics: ["Health"])
        #expect(outbox.posts.count == 1)             // unchanged stage stays quiet
    }

    @Test func committeeChurnUnfollowedTopicsAndFailedBillsStayQuiet() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        let before = [bill("1", .introduced), bill("2", .inCommittee, topic: "Taxation"), bill("3", .inCommittee)]
        await subject.checkForMilestones(in: before, followedTopics: ["Health"])

        let after = [
            bill("1", .inCommittee),                                  // not a milestone
            bill("2", .passedHouse, topic: "Taxation"),               // not followed
            bill("3", .passedHouse, failed: .senate),                 // defeated
        ]
        await subject.checkForMilestones(in: after, followedTopics: ["Health"])
        #expect(outbox.posts.isEmpty)
    }

    @Test func followingATopicLaterDoesNotReplayItsHistory() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        // Seen and advanced while Taxation wasn't followed…
        await subject.checkForMilestones(in: [bill("9", .inCommittee, topic: "Taxation")], followedTopics: [])
        await subject.checkForMilestones(in: [bill("9", .passedHouse, topic: "Taxation")], followedTopics: [])
        // …so following it now finds nothing new.
        await subject.checkForMilestones(in: [bill("9", .passedHouse, topic: "Taxation")], followedTopics: ["Taxation"])
        #expect(outbox.posts.isEmpty)
        // A later milestone does alert. (Not "Enacted": with "New laws" on,
        // that one is left to the New Law alert — see the stand-down test.)
        await subject.checkForMilestones(in: [bill("9", .toPresident, topic: "Taxation")], followedTopics: ["Taxation"])
        #expect(outbox.posts.map(\.title) == ["Taxation: To President"])
    }

    /// The background refresh uses its own throwaway instance in the same
    /// process; the long-lived foreground one must not announce it again.
    @Test func aLongLivedInstanceDoesNotReplayWhatAnotherAnnounced() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let foreground = notifier(defaults, outbox)
        await foreground.checkForMilestones(in: [bill("1", .inCommittee)], followedTopics: ["Health"])

        await notifier(defaults, outbox).checkForMilestones(in: [bill("1", .passedHouse)], followedTopics: ["Health"])
        #expect(outbox.posts.count == 1)

        await foreground.checkForMilestones(in: [bill("1", .passedHouse)], followedTopics: ["Health"])
        #expect(outbox.posts.count == 1)
    }

    /// One event, one alert: bookmarked bills are the bookmark store's to
    /// announce, and enactments are "New Law"'s while that category is on.
    @Test func standsDownForBillsAnotherNotifierCovers() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let subject = notifier(defaults, outbox)
        await subject.checkForMilestones(in: [bill("1", .inCommittee), bill("2", .toPresident)], followedTopics: ["Health"])
        await subject.checkForMilestones(
            in: [bill("1", .passedHouse), bill("2", .enacted)],
            followedTopics: ["Health"],
            coveredElsewhere: ["119-HR-1"]
        )
        #expect(outbox.posts.isEmpty)

        // With "New laws" off, the topic alert is the only one left to say it.
        NotificationCategory.newLaws.setEnabled(false, in: defaults)
        await subject.checkForMilestones(in: [bill("3", .toPresident)], followedTopics: ["Health"])
        await subject.checkForMilestones(in: [bill("3", .enacted)], followedTopics: ["Health"])
        #expect(outbox.posts.map(\.title) == ["Health: Enacted"])
    }

    @Test func burstsCollapseIntoOneSummary() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        let numbers = (1...5).map(String.init)
        await subject.checkForMilestones(in: numbers.map { bill($0, .inCommittee) }, followedTopics: ["Health"])
        await subject.checkForMilestones(in: numbers.map { bill($0, .passedHouse) }, followedTopics: ["Health"])
        #expect(outbox.posts.count == 1)
        #expect(outbox.posts.first?.title == "Topics you follow")
    }

    @Test func settingsSwitchSilencesWithoutLosingState() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let subject = notifier(defaults, outbox)
        await subject.checkForMilestones(in: [bill("1", .inCommittee)], followedTopics: ["Health"])
        NotificationCategory.followedTopics.setEnabled(false, in: defaults)
        await subject.checkForMilestones(in: [bill("1", .passedHouse)], followedTopics: ["Health"])
        NotificationCategory.followedTopics.setEnabled(true, in: defaults)
        await subject.checkForMilestones(in: [bill("1", .passedHouse)], followedTopics: ["Health"])
        #expect(outbox.posts.isEmpty)
    }
}
