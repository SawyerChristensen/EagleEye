//
//  EnactedLawsNotifier.swift
//  EagleEye
//
//  Fires a local notification the moment any bill in the home feed newly
//  reaches "Enacted" status, so users learn about new laws without having to
//  bookmark every bill up front. Complements BookmarksStore, which only
//  covers bills the user chose to follow.
//

import Foundation
import Observation

@MainActor
@Observable
final class EnactedLawsNotifier {
    /// The status last recorded for each bill this notifier has seen, keyed by
    /// `Bill.stableKey`, so a later refresh can tell whether it just became
    /// enacted. A bill's first sighting only records its status and never
    /// fires a notification, so laws already enacted before the app noticed
    /// them (e.g. right after install, or paged in via "load more") don't
    /// flood the user with backlog.
    private var lastKnownStatuses: [String: BillStatus]
    private let defaults: UserDefaults
    /// Injected so tests can capture notifications instead of posting them.
    private let post: (_ title: String, _ body: String) async -> Void

    init(
        defaults: UserDefaults = .standard,
        post: @escaping (_ title: String, _ body: String) async -> Void = { title, body in
            await LocalNotifications.post(title: title, body: body)
        }
    ) {
        self.defaults = defaults
        self.post = post
        lastKnownStatuses = Self.loadStatuses(from: defaults)
    }

    /// Compares freshly fetched bills against their last known status and
    /// notifies about any that transitioned to "Enacted" since the previous
    /// refresh. Awaits each notification so a background refresh doesn't return
    /// (and let the app suspend) before the alerts are actually scheduled.
    /// - Parameter coveredElsewhere: `BookmarksStore.announcedKeys`, the bills
    ///   whose enactment that store announces itself.
    func checkForNewlyEnacted(in bills: [Bill], coveredElsewhere: Set<String> = []) async {
        // Re-read from disk so a background pass in this process isn't replayed.
        lastKnownStatuses = Self.loadStatuses(from: defaults)
        var newlyEnacted: [Bill] = []
        for bill in bills {
            guard let key = bill.stableKey else { continue }
            if let previous = lastKnownStatuses[key], previous != .enacted, bill.status == .enacted,
               !coveredElsewhere.contains(key) {
                newlyEnacted.append(bill)
            }
            lastKnownStatuses[key] = bill.status
        }
        defaults.set(lastKnownStatuses.mapValues(\.rawValue), forKey: Self.statusesKey)

        guard NotificationCategory.newLaws.isEnabled(in: defaults) else { return }
        for bill in newlyEnacted {
            await post(
                String(localized: "New Law", comment: "Local notification title when a bill in the feed is signed into law."),
                bill.displayName
            )
        }
    }

    // MARK: - Persistence

    private static let statusesKey = "enactedNotifierBillStatuses"

    private static func loadStatuses(from defaults: UserDefaults) -> [String: BillStatus] {
        guard let raw = defaults.dictionary(forKey: statusesKey) as? [String: String] else { return [:] }
        return raw.compactMapValues(BillStatus.init(rawValue:))
    }
}
