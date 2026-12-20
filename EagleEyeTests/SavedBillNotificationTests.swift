//
//  SavedBillNotificationTests.swift
//  EagleEyeTests
//
//  Pins "one event, one alert" for bookmarked bills and new laws: a bookmarked
//  bill that becomes law isn't also announced as "New Law" (or as a followed
//  topic), nothing a background refresh announced is repeated by the app's
//  long-lived stores, and refreshes that overlap don't both announce a change.
//

import Testing
import Foundation
@testable import Politica

@MainActor
struct SavedBillNotificationTests {

    private final class Outbox { var posts: [(title: String, body: String)] = [] }

    /// One set of notifiers sharing storage with the others in a test, the way
    /// the live app and a background refresh do.
    @MainActor private struct Process {
        let bookmarks: BookmarksStore
        let laws: EnactedLawsNotifier
        let topics: TopicAlertNotifier

        /// The same order as `ContentView.refreshBills` and
        /// `BillRefreshScheduler.handleAppRefresh`.
        func refresh(_ feed: [Bill], followedTopics: Set<String> = []) async {
            await bookmarks.refresh(feedBills: feed)
            let announced = bookmarks.announcedKeys
            await laws.checkForNewlyEnacted(in: feed, coveredElsewhere: announced)
            await topics.checkForMilestones(in: feed, followedTopics: followedTopics, coveredElsewhere: announced)
        }
    }

    private func freshDefaults() -> UserDefaults {
        let name = "SavedBillNotificationTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func process(_ defaults: UserDefaults, _ outbox: Outbox) -> Process {
        // Posting really suspends, which is what lets overlapping refreshes
        // interleave, so the stand-in has to as well.
        let post: (String, String) async -> Void = { title, body in
            try? await Task.sleep(for: .milliseconds(20))
            outbox.posts.append((title, body))
        }
        return Process(
            bookmarks: BookmarksStore(defaults: defaults, post: post),
            laws: EnactedLawsNotifier(defaults: defaults, post: post),
            topics: TopicAlertNotifier(defaults: defaults, post: post)
        )
    }

    private func bill(_ number: String, _ status: BillStatus, failed: Chamber? = nil) -> Bill {
        Bill(title: "Bill \(number) — H.R. \(number)", summary: "", chamber: .house, status: status, latestActionDate: Date(), topics: ["Health"], failedChamber: failed, congress: 119, billType: "HR", billNumber: number)
    }

    // MARK: - Bookmarked bills

    @Test func aSavedBillBecomingLawAlertsOnce() async {
        let defaults = freshDefaults(), outbox = Outbox()
        let app = process(defaults, outbox)
        app.bookmarks.toggleBookmark(for: bill("1", .toPresident))
        await app.refresh([bill("1", .toPresident)])
        #expect(outbox.posts.isEmpty)

        await app.refresh([bill("1", .enacted)])
        #expect(outbox.posts.map(\.title) == ["Bill 1"])
        #expect(app.bookmarks.bookmarkedKeys.isEmpty)

        await app.refresh([bill("1", .enacted)])
        #expect(outbox.posts.count == 1)
    }

    @Test func aSavedLawStaysQuietInAFollowedTopicWhenNewLawsAreOff() async {
        let defaults = freshDefaults(), outbox = Outbox()
        NotificationCategory.newLaws.setEnabled(false, in: defaults)
        let app = process(defaults, outbox)
        app.bookmarks.toggleBookmark(for: bill("1", .toPresident))
        await app.refresh([bill("1", .toPresident)], followedTopics: ["Health"])
        await app.refresh([bill("1", .enacted)], followedTopics: ["Health"])
        #expect(outbox.posts.map(\.title) == ["Bill 1"])
    }

    /// The feed can lag: the bookmark is re-fetched by identifier and announced
    /// first, and the enacted bill only turns up in the feed on a later refresh.
    @Test func aSavedLawReachingTheFeedLaterIsNotAnnouncedAgain() async {
        let defaults = freshDefaults(), outbox = Outbox()
        let app = process(defaults, outbox)
        app.bookmarks.toggleBookmark(for: bill("1", .toPresident))
        await app.refresh([bill("1", .toPresident)])
        await app.bookmarks.checkForUpdates(in: [bill("1", .enacted)])
        await app.refresh([bill("1", .enacted)])
        #expect(outbox.posts.map(\.title) == ["Bill 1"])
    }

    @Test(arguments: [(BillStatus.enacted, Chamber?.none), (.inCommittee, .house), (.toPresident, nil)])
    func aBackgroundAlertIsNotRepeatedInTheForeground(status: BillStatus, failed: Chamber?) async {
        let defaults = freshDefaults(), outbox = Outbox()
        let app = process(defaults, outbox)
        app.bookmarks.toggleBookmark(for: bill("1", .passedHouse))
        await app.refresh([bill("1", .passedHouse)])

        await process(defaults, outbox).refresh([bill("1", status, failed: failed)])
        #expect(outbox.posts.count == 1)
        await app.refresh([bill("1", status, failed: failed)])
        #expect(outbox.posts.count == 1)
        // A dead end drops the bookmark, including from the instance on screen.
        #expect(app.bookmarks.bookmarkedKeys.isEmpty == (status != .toPresident))
    }

    @Test(arguments: [BillStatus.toPresident, .enacted])
    func overlappingRefreshesAlertOnce(status: BillStatus) async {
        let defaults = freshDefaults(), outbox = Outbox()
        let app = process(defaults, outbox), background = process(defaults, outbox)
        app.bookmarks.toggleBookmark(for: bill("1", .passedHouse))
        await app.refresh([bill("1", .passedHouse)])

        let feed = [bill("1", status)]
        async let first: Void = app.refresh(feed)
        async let second: Void = app.refresh(feed)
        async let third: Void = background.refresh(feed)
        _ = await (first, second, third)
        #expect(outbox.posts.map(\.title) == ["Bill 1"])
    }

    @Test func savedBillsSwitchedOffStillGetsTheNewLawAlert() async {
        let defaults = freshDefaults(), outbox = Outbox()
        NotificationCategory.savedBills.setEnabled(false, in: defaults)
        let app = process(defaults, outbox)
        app.bookmarks.toggleBookmark(for: bill("1", .toPresident))
        await app.refresh([bill("1", .toPresident)])
        await app.refresh([bill("1", .enacted)])
        #expect(outbox.posts.map(\.body) == ["Bill 1"])   // "New Law", not the bookmark's
        #expect(app.bookmarks.bookmarkedKeys.isEmpty)
    }

    // MARK: - Bills nobody saved

    @Test func anUnsavedLawAlertsOnceAcrossBackgroundAndForeground() async {
        let defaults = freshDefaults(), outbox = Outbox()
        let app = process(defaults, outbox)
        await app.refresh([bill("1", .toPresident)])
        await process(defaults, outbox).refresh([bill("1", .enacted)])
        await app.refresh([bill("1", .enacted)])
        #expect(outbox.posts.map(\.body) == ["Bill 1"])
    }
}
