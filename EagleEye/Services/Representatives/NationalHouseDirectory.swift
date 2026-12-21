//
//  NationalHouseDirectory.swift
//  EagleEye
//
//  Loads every current U.S. House member nationwide, independent of the
//  user's own delegation, so the district map can fill in every congressional
//  district with its representative's party color and show that district's
//  own representative when tapped — not just the user's home district.
//

import Foundation
import Observation

@MainActor
@Observable
final class NationalHouseDirectory {
    private(set) var members: [Representative] = []
    /// The Congress `members` sit in, whose map their district numbers are
    /// on. `nil` until a roster is on hand.
    private(set) var congress: Int?

    private let service: CongressService
    private let defaults: UserDefaults
    private var refresh = NationalRosterRefresh()

    init(service: CongressService = CongressService(), defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
    }

    /// All current House members representing a given state, sorted by
    /// district number.
    func representatives(forState state: String) -> [Representative] {
        members
            .filter { $0.state == state }
            .sorted { ($0.district ?? 0) < ($1.district ?? 0) }
    }

    /// Shows the roster saved by an earlier launch, if nothing is on hand yet,
    /// so the map can pick the right Congress's lines before any network call.
    func restoreCachedRoster() async {
        guard members.isEmpty, let cached = await Self.loadCacheOffMain(defaults) else { return }
        guard members.isEmpty else { return }
        apply(cached)
    }

    /// Fetches every current House member nationwide once per app session —
    /// the roster doesn't change often enough to warrant refetching every
    /// time the map appears — and again while the one on hand is from a
    /// Congress that's no longer sitting, so the map moves to the new members
    /// (and their lines) once Congress.gov lists them. Leaves any cached roster
    /// in place on failure (e.g. no API key configured).
    func loadIfNeeded() async {
        await restoreCachedRoster()
        let now = service.today()
        guard refresh.shouldFetch(rosterCongress: congress, now: now) else { return }
        refresh.lastAttempt = now
        guard let fetched = try? await service.currentHouseRoster(), !fetched.members.isEmpty else { return }
        apply(fetched)
        Self.saveCache(fetched, to: defaults)
    }

    private func apply(_ roster: CongressService.NationalRoster) {
        members = roster.members
        congress = roster.congress
    }

    // MARK: - Cache

    nonisolated private static let cacheKey = "cachedNationalHouseRoster"
    /// Before the roster carried its Congress. Every build that wrote it read
    /// the 119th: the number was fixed at 119 until the 120th was due.
    nonisolated private static let legacyCacheKey = "cachedNationalHouseMembers"
    nonisolated private static let legacyCacheCongress = 119

    /// Persists the roster on disk so it's available immediately (and offline)
    /// on the next launch, without waiting on a fresh fetch.
    private static func saveCache(_ roster: CongressService.NationalRoster, to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(roster) {
            defaults.set(data, forKey: cacheKey)
            defaults.removeObject(forKey: legacyCacheKey)
        }
    }

    nonisolated private static func loadCache(_ defaults: UserDefaults) -> CongressService.NationalRoster? {
        if let data = defaults.data(forKey: cacheKey) {
            return try? JSONDecoder().decode(CongressService.NationalRoster.self, from: data)
        }
        guard let data = defaults.data(forKey: legacyCacheKey),
              let members = try? JSONDecoder().decode([Representative].self, from: data) else { return nil }
        return CongressService.NationalRoster(congress: legacyCacheCongress, members: members)
    }

    /// Decodes the cached roster on a background task so the ~435-member JSON
    /// parse never blocks the main thread during launch prefetch.
    private static func loadCacheOffMain(_ defaults: UserDefaults) async -> CongressService.NationalRoster? {
        await Task.detached(priority: .utility) { loadCache(defaults) }.value
    }
}

/// When a nationwide roster is worth fetching: whenever there's none on hand,
/// once an app session otherwise, and again every so often while the one on
/// hand is from a Congress that's no longer sitting. That covers an app left
/// running across the noon on January 3 when a new Congress is sworn in, and
/// the first days after, when Congress.gov may still list only the old one.
struct NationalRosterRefresh {
    static let staleRosterRetry: TimeInterval = 15 * 60

    var lastAttempt: Date?

    /// `rosterCongress` is `nil` when there's no roster on hand.
    func shouldFetch(rosterCongress: Int?, now: Date) -> Bool {
        guard let lastAttempt, let rosterCongress else { return true }
        guard rosterCongress != CongressService.congress(on: now) else { return false }
        return now.timeIntervalSince(lastAttempt) >= Self.staleRosterRetry
    }
}
