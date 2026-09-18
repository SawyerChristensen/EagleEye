//
//  TopicAlertNotifier.swift
//  EagleEye
//
//  Alerts the user when a bill in a policy area they follow reaches a real
//  milestone — clears a chamber, goes to the president, or becomes law.
//  Introductions and committee referrals are deliberately ignored: hundreds
//  happen a week and none of them is news.
//
//  Like the other notifiers, a bill's first sighting only records its stage, so
//  following a topic (or installing the app) never replays what already
//  happened.
//

import Foundation

@MainActor
final class TopicAlertNotifier {
    private var lastKnownStages: [String: String]
    private let defaults: UserDefaults
    private let post: (_ title: String, _ body: String) async -> Void

    private static let storageKey = "topicAlertNotifier.lastKnownStages.v1"
    /// More alerts than this in one pass collapse into a single summary.
    static let individualAlertLimit = 3

    init(
        defaults: UserDefaults = .standard,
        post: @escaping (_ title: String, _ body: String) async -> Void = { title, body in
            await LocalNotifications.post(title: title, body: body)
        }
    ) {
        self.defaults = defaults
        self.post = post
        lastKnownStages = (defaults.dictionary(forKey: Self.storageKey) as? [String: String]) ?? [:]
    }

    /// The stages worth interrupting someone for.
    static func isMilestone(_ status: BillStatus) -> Bool {
        switch status {
        case .passedHouse, .passedSenate, .toPresident, .enacted: true
        case .introduced, .inCommittee: false
        }
    }

    /// - Parameter coveredElsewhere: bills another notifier already announces
    ///   (bookmarked ones), so one event doesn't arrive as two or three alerts.
    func checkForMilestones(in bills: [Bill], followedTopics: Set<String>, coveredElsewhere: Set<String> = []) async {
        // Re-read what's on disk first. The background refresh runs with its own
        // throwaway instance in this same process; a long-lived foreground
        // instance that trusted its launch-time copy would announce everything
        // the background pass already had.
        lastKnownStages = (defaults.dictionary(forKey: Self.storageKey) as? [String: String]) ?? [:]
        var advanced: [Bill] = []
        for bill in bills {
            guard let key = bill.stableKey else { continue }
            let stage = bill.status.rawValue
            let isFollowed = bill.topics.contains { followedTopics.contains(FollowedTopicsStore.canonical($0)) }
            if isFollowed, !bill.failed, Self.isMilestone(bill.status),
               let previous = lastKnownStages[key], previous != stage,
               !coveredElsewhere.contains(key),
               // "New Law" already goes out for every enactment when that
               // category is on; don't say it twice.
               !(bill.status == .enacted && NotificationCategory.newLaws.isEnabled(in: defaults)) {
                advanced.append(bill)
            }
            // Every bill is recorded, followed or not, so that following a
            // topic later doesn't make its existing bills look newly moved.
            lastKnownStages[key] = stage
        }
        defaults.set(lastKnownStages, forKey: Self.storageKey)

        guard !advanced.isEmpty, NotificationCategory.followedTopics.isEnabled(in: defaults) else { return }

        if advanced.count > Self.individualAlertLimit {
            await post(
                String(localized: "Topics you follow", comment: "Local notification title summarizing several bills that advanced in topics the user follows."),
                String(localized: "\(advanced.count) bills in topics you follow moved forward. Open Politica to see them.", comment: "Local notification body. Placeholder is the number of bills.")
            )
            return
        }
        for bill in advanced {
            let topic = bill.topics.first { followedTopics.contains(FollowedTopicsStore.canonical($0)) } ?? ""
            await post(
                "\(PolicyArea.localizedName(for: topic)): \(bill.status.displayLabel(chamber: bill.chamber))",
                bill.displayName
            )
        }
    }
}
