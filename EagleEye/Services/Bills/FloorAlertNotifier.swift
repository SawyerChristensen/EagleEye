//
//  FloorAlertNotifier.swift
//  EagleEye
//
//  "Coming to a vote this week" — alerts the user when a bill they've saved or
//  taken a stance on appears on the House's floor schedule (`HouseFloorService`).
//  It's the one alert in the app that arrives *before* the vote, which is when
//  calling a representative can still change something.
//
//  Each bill alerts once per scheduled week. It falls under the "Saved bill
//  updates" notification switch: it's news about a bill the user chose to track.
//

import Foundation

@MainActor
final class FloorAlertNotifier {
    /// "week|billKey" pairs already alerted, so a bill that stays on the
    /// schedule across refreshes — or across launches — is announced once.
    private var alerted: Set<String>
    private let defaults: UserDefaults
    private let post: (_ title: String, _ body: String) async -> Void

    private static let storageKey = "floorAlertNotifier.alerted.v1"
    /// Old weeks' entries are pruned past this many, newest kept.
    private static let historyLimit = 200

    init(
        defaults: UserDefaults = .standard,
        post: @escaping (_ title: String, _ body: String) async -> Void = { title, body in
            await LocalNotifications.post(title: title, body: body)
        }
    ) {
        self.defaults = defaults
        self.post = post
        alerted = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
    }

    /// - Parameters:
    ///   - trackedKeys: bill keys ("119-HR-5334") the user has bookmarked or
    ///     taken a stance on. Compared case-insensitively on the measure type.
    ///   - isHouseAway: once the House has left for the week the votes are
    ///     behind it, so there's nothing left to be early about.
    ///   - alreadyActedOn: tracked bills the House has already voted on (it
    ///     passed them, or they've moved past it). The Clerk's weekly file
    ///     keeps listing a bill after its vote, so without this a bill that
    ///     passed on Tuesday would be announced as "coming to a vote" when the
    ///     user bookmarks it on Wednesday.
    func check(schedule: HouseFloorSchedule?, trackedKeys: Set<String>, alreadyActedOn: Set<String> = [], isHouseAway: Bool) async {
        guard let schedule, !isHouseAway, !trackedKeys.isEmpty else { return }
        // Pick up anything a background pass in this process already announced.
        alerted = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
        let done = Set(alreadyActedOn.map { $0.uppercased() })
        let tracked = Set(trackedKeys.map { $0.uppercased() })
        let week = Int(schedule.weekOf.timeIntervalSince1970 / 86_400)

        var fresh: [HouseFloorItem] = []
        var seenThisPass = Set<String>()
        for item in schedule.categories.flatMap(\.items) {
            guard let reference = item.reference,
                  let key = AlignmentCalculator.normalizedKey(congress: reference.congress, type: reference.type, number: reference.number),
                  tracked.contains(key), !done.contains(key) else { continue }
            let marker = "\(week)|\(key)"
            // The same measure can be listed twice in a week (e.g. a rule and
            // the bill itself); one alert covers it.
            guard !alerted.contains(marker), seenThisPass.insert(marker).inserted else { continue }
            alerted.insert(marker)
            fresh.append(item)
        }
        guard !fresh.isEmpty else { return }

        // Markers begin with the week number, so a descending sort keeps the newest.
        let kept = alerted.sorted(by: >).prefix(Self.historyLimit)
        alerted = Set(kept)
        defaults.set(Array(kept), forKey: Self.storageKey)

        guard NotificationCategory.savedBills.isEnabled(in: defaults) else { return }
        for item in fresh {
            await post(
                String(localized: "Coming to a House vote this week", comment: "Local notification title when a bill the user tracks is on the House floor schedule."),
                item.title.isEmpty ? item.label : "\(item.label): \(item.title)"
            )
        }
    }
}

// MARK: - House floor status
//
// Here rather than in Bill.swift: that file is also compiled into the widget
// target, which has no `AlignmentCalculator`.

extension Bill {
    /// Whether the House has already held its vote on this bill, as far as its
    /// status shows: it passed the House (and is waiting on the Senate), has
    /// cleared both chambers, or was defeated. A bill that has only passed the
    /// *Senate* still has its House vote ahead, as does anything earlier.
    var houseHasActed: Bool {
        if failed { return true }
        switch status {
        case .passedHouse, .toPresident, .enacted: return true
        case .introduced, .inCommittee, .passedSenate: return false
        }
    }

    /// Normalized keys of the bills in `bills` the House has already acted on.
    static func keysTheHouseHasActedOn(in bills: [Bill]) -> Set<String> {
        Set(bills.filter(\.houseHasActed).compactMap {
            AlignmentCalculator.normalizedKey(congress: $0.congress, type: $0.billType, number: $0.billNumber)
        })
    }
}
