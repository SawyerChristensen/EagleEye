//
//  RepVoteNotifierTests.swift
//  EagleEyeTests
//
//  Pins `RepVoteNotifier`'s alerting rules with a capturing `post` closure:
//
//    • a member's first sighting records their votes and never alerts;
//    • only votes not seen before alert, newest first, titled with the
//      member's surname and position and bodied with the bill's bare name;
//    • un-enriched members (no votes loaded) are ignored rather than treated
//      as "everything is new" on the next pass;
//    • more than `individualAlertLimit` new votes collapse into one summary;
//    • the Settings switch silences alerts but still records what was seen;
//    • seen-state survives a new instance; a same-bill vote on a later day
//      counts as new.
//

import Testing
import Foundation
@testable import Politica

@MainActor
struct RepVoteNotifierTests {

    private final class Outbox {
        var posts: [(title: String, body: String)] = []
    }

    private func freshDefaults() -> UserDefaults {
        let name = "RepVoteNotifierTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func notifier(_ defaults: UserDefaults, _ outbox: Outbox) -> RepVoteNotifier {
        RepVoteNotifier(defaults: defaults) { title, body in outbox.posts.append((title, body)) }
    }

    private func vote(_ number: String, _ position: VotePosition = .yea, daysAgo: Double = 1) -> VoteRecord {
        VoteRecord(billTitle: "Bill \(number) — H.R. \(number)", position: position, date: Date(timeIntervalSince1970: 1_790_000_000 - daysAgo * 86_400), question: "On Passage", congress: 119, type: "HR", number: number)
    }

    private func member(_ votes: [VoteRecord], name: String = "Suzanne Bonamici", id: String = "B001278") -> Representative {
        Representative(name: name, party: .democrat, office: .representative, state: "Oregon", bioguideID: id, officeLatitude: 0, officeLongitude: 0, keyVotes: votes)
    }

    @Test func firstSightingRecordsWithoutAlerting() async {
        let outbox = Outbox()
        await notifier(freshDefaults(), outbox).checkForNewVotes(in: [member([vote("1"), vote("2")])])
        #expect(outbox.posts.isEmpty)
    }

    @Test func onlyUnseenVotesAlert() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        await subject.checkForNewVotes(in: [member([vote("1")])])
        await subject.checkForNewVotes(in: [member([vote("2", .nay, daysAgo: 0), vote("1")])])

        #expect(outbox.posts.count == 1)
        #expect(outbox.posts.first?.title == "Bonamici voted Nay")
        #expect(outbox.posts.first?.body == "Bill 2")

        // Nothing new on the next pass.
        await subject.checkForNewVotes(in: [member([vote("2", .nay, daysAgo: 0), vote("1")])])
        #expect(outbox.posts.count == 1)
    }

    @Test func unenrichedMemberIsIgnoredNotReset() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        await subject.checkForNewVotes(in: [member([vote("1")])])
        await subject.checkForNewVotes(in: [member([])])
        await subject.checkForNewVotes(in: [member([vote("1")])])
        #expect(outbox.posts.isEmpty)
    }

    @Test func manyNewVotesCollapseIntoOneSummary() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        await subject.checkForNewVotes(in: [member([vote("1")])])
        let burst = (2...6).map { vote(String($0), daysAgo: 0) } + [vote("1")]
        await subject.checkForNewVotes(in: [member(burst)])
        #expect(outbox.posts.count == 1)
        #expect(outbox.posts.first?.title == "Your representatives voted")
        #expect(outbox.posts.first?.body.contains("5") == true)
    }

    @Test func switchedOffCategoryStaysSilentButStillRecords() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let subject = notifier(defaults, outbox)
        await subject.checkForNewVotes(in: [member([vote("1")])])

        NotificationCategory.representativeVotes.setEnabled(false, in: defaults)
        await subject.checkForNewVotes(in: [member([vote("2", daysAgo: 0), vote("1")])])
        #expect(outbox.posts.isEmpty)

        // Turning it back on must not replay what was missed.
        NotificationCategory.representativeVotes.setEnabled(true, in: defaults)
        await subject.checkForNewVotes(in: [member([vote("2", daysAgo: 0), vote("1")])])
        #expect(outbox.posts.isEmpty)
    }

    @Test func seenStateSurvivesANewInstance() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        await notifier(defaults, outbox).checkForNewVotes(in: [member([vote("1")])])
        await notifier(defaults, outbox).checkForNewVotes(in: [member([vote("1")])])
        #expect(outbox.posts.isEmpty)
    }

    @Test func laterVoteOnTheSameBillCountsAsNew() async {
        let outbox = Outbox()
        let subject = notifier(freshDefaults(), outbox)
        await subject.checkForNewVotes(in: [member([vote("1", daysAgo: 10)])])
        await subject.checkForNewVotes(in: [member([vote("1", .nay, daysAgo: 0), vote("1", daysAgo: 10)])])
        #expect(outbox.posts.count == 1)
    }

    @Test func aLongLivedInstanceDoesNotReplayWhatAnotherAnnounced() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let foreground = notifier(defaults, outbox)
        await foreground.checkForNewVotes(in: [member([vote("1")])])

        let updated = [member([vote("2", daysAgo: 0), vote("1")])]
        await notifier(defaults, outbox).checkForNewVotes(in: updated)   // the background pass
        #expect(outbox.posts.count == 1)
        await foreground.checkForNewVotes(in: updated)
        #expect(outbox.posts.count == 1)
    }

    /// Switched back on after weeks off (during which the background pass skips
    /// members entirely): start from now rather than dumping the backlog.
    @Test func resettingTheBaselineSuppressesTheBacklog() async {
        let defaults = freshDefaults()
        let outbox = Outbox()
        let subject = notifier(defaults, outbox)
        await subject.checkForNewVotes(in: [member([vote("1")])])

        RepVoteNotifier.resetBaseline(in: defaults)
        await subject.checkForNewVotes(in: [member([vote("3", daysAgo: 0), vote("2", daysAgo: 0), vote("1")])])
        #expect(outbox.posts.isEmpty)

        await subject.checkForNewVotes(in: [member([vote("4", daysAgo: 0), vote("3", daysAgo: 0), vote("2", daysAgo: 0), vote("1")])])
        #expect(outbox.posts.count == 1)
    }

    @Test func categoriesDefaultToOn() {
        let defaults = freshDefaults()
        for category in NotificationCategory.allCases {
            #expect(category.isEnabled(in: defaults))
        }
    }
}
