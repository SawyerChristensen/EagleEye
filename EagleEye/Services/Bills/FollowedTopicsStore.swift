//
//  FollowedTopicsStore.swift
//  EagleEye
//
//  The policy areas the user has chosen to follow. Drives the home feed's
//  "Following" filter and `TopicAlertNotifier`'s alerts. On-device and
//  UserDefaults-backed like the other personal stores; topics are stored by
//  their canonical English `PolicyArea.rawValue`, the same string bills carry.
//

import Foundation
import Observation

@MainActor
@Observable
final class FollowedTopicsStore {
    private(set) var topics: Set<String> = []

    private let defaults: UserDefaults
    nonisolated static let storageKey = "followedTopics.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        topics = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
    }

    func isFollowing(_ topic: String) -> Bool {
        topics.contains(Self.canonical(topic))
    }

    func toggle(_ topic: String) {
        let key = Self.canonical(topic)
        if topics.contains(key) { topics.remove(key) } else { topics.insert(key) }
        defaults.set(topics.sorted(), forKey: Self.storageKey)
    }

    /// Whether any of a bill's topics is followed.
    func follows(_ bill: Bill) -> Bool {
        bill.topics.contains { isFollowing($0) }
    }

    /// Bills arrive with Congress.gov's casing, which has drifted before;
    /// resolving through `PolicyArea` keeps "health" and "Health" one topic.
    static func canonical(_ topic: String) -> String {
        PolicyArea.named(topic)?.rawValue ?? topic
    }

    /// The followed topics as read straight from storage, for the background
    /// refresh, which has no live store.
    nonisolated static func storedTopics(in defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: storageKey) ?? [])
    }
}
