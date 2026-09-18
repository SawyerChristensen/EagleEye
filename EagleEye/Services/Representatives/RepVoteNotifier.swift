//
//  RepVoteNotifier.swift
//  EagleEye
//
//  Tells the user when one of their own members of Congress casts a new
//  passage vote — "Bonamici voted Nay · PROOF Act" — so they hear how they were
//  represented without having to go looking. Works off the delegation's
//  `keyVotes`, which `RepresentativesStore` already refreshes on launch and
//  which the background refresh reloads, so it adds no requests of its own.
//

import Foundation

@MainActor
final class RepVoteNotifier {
    /// Votes already seen, per member. A member's first sighting only records
    /// their current votes — otherwise setting up the app (or moving districts)
    /// would dump their whole recent history as a burst of alerts.
    private var seenVoteKeys: [String: [String]]

    private let defaults: UserDefaults
    /// Injected so tests can capture notifications instead of posting them.
    private let post: (_ title: String, _ body: String) async -> Void

    nonisolated private static let storageKey = "repVoteNotifier.seenVoteKeys.v1"
    /// Per-member history kept for de-duplication; older keys fall off the end.
    private static let historyLimit = 120
    /// More new votes than this in one pass are rolled into a single summary.
    static let individualAlertLimit = 3

    init(
        defaults: UserDefaults = .standard,
        post: @escaping (_ title: String, _ body: String) async -> Void = { title, body in
            await LocalNotifications.post(title: title, body: body)
        }
    ) {
        self.defaults = defaults
        self.post = post
        seenVoteKeys = (defaults.dictionary(forKey: Self.storageKey) as? [String: [String]]) ?? [:]
    }

    /// Records the delegation's current votes and notifies about any that are
    /// new since the last pass.
    func checkForNewVotes(in representatives: [Representative]) async {
        // Re-read from disk: a background pass in this same process may have
        // recorded (and announced) votes since this instance was created.
        seenVoteKeys = (defaults.dictionary(forKey: Self.storageKey) as? [String: [String]]) ?? [:]
        var fresh: [(representative: Representative, vote: VoteRecord)] = []

        for representative in representatives {
            // An un-enriched member (no votes loaded yet) says nothing about
            // what they have or haven't voted on; don't record or compare.
            guard !representative.keyVotes.isEmpty else { continue }
            let memberKey = Self.memberKey(for: representative)
            let known = seenVoteKeys[memberKey]
            let knownSet = Set(known ?? [])

            let currentKeys = representative.keyVotes.map(Self.voteKey(for:))
            if known != nil {
                for (vote, key) in zip(representative.keyVotes, currentKeys) where !knownSet.contains(key) {
                    fresh.append((representative, vote))
                }
            }
            // Newest first, de-duplicated, capped.
            var merged = currentKeys
            for key in known ?? [] where !merged.contains(key) { merged.append(key) }
            seenVoteKeys[memberKey] = Array(merged.prefix(Self.historyLimit))
        }
        defaults.set(seenVoteKeys, forKey: Self.storageKey)

        guard !fresh.isEmpty, NotificationCategory.representativeVotes.isEnabled(in: defaults) else { return }
        fresh.sort { $0.vote.date > $1.vote.date }

        if fresh.count > Self.individualAlertLimit {
            await post(
                String(localized: "Your representatives voted", comment: "Local notification title summarizing several new votes by the user's members of Congress."),
                String(localized: "\(fresh.count) new votes by your members of Congress. Open Politica to see how they voted.", comment: "Local notification body. Placeholder is the number of new votes.")
            )
            return
        }
        for item in fresh {
            let surname = MemberVote.lastName(fromDisplayName: item.representative.name)
            let position = item.vote.position.localizedName
            await post(
                String(localized: "\(surname) voted \(position)", comment: "Local notification title when one of the user's members of Congress casts a vote. First placeholder is the member's surname, second is Yea / Nay / Present / Did Not Vote."),
                Self.billName(for: item.vote)
            )
        }
    }

    /// Forgets what has been seen, so the next pass records a fresh baseline
    /// instead of alerting. Called when the category is switched back on: the
    /// background refresh skips members entirely while it's off, and without
    /// this every vote cast in the meantime would arrive as one burst.
    nonisolated static func resetBaseline(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    // MARK: - Keys

    nonisolated static func memberKey(for representative: Representative) -> String {
        representative.bioguideID ?? "\(representative.state)|\(representative.name)"
    }

    /// Identifies one vote: the measure plus the day, so a later, separate vote
    /// on the same bill (e.g. a conference report) still counts as new.
    nonisolated static func voteKey(for vote: VoteRecord) -> String {
        let measure = AlignmentCalculator.normalizedKey(congress: vote.congress, type: vote.type, number: vote.number)
            ?? vote.billTitle
        let day = Int(vote.date.timeIntervalSince1970 / 86_400)
        return "\(measure)@\(day)"
    }

    /// The measure's name without its trailing " — H.R. 123" code.
    nonisolated static func billName(for vote: VoteRecord) -> String {
        vote.billTitle.components(separatedBy: " — ").first ?? vote.billTitle
    }
}
