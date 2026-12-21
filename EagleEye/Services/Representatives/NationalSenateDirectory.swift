//
//  NationalSenateDirectory.swift
//  EagleEye
//
//  Loads every current U.S. Senator nationwide, independent of the user's own
//  delegation, so the district map's state-level sheet can show a tapped
//  state's two senators — not just the user's own. Mirrors
//  `NationalHouseDirectory`.
//

import Foundation
import Observation

@MainActor
@Observable
final class NationalSenateDirectory {
    private(set) var members: [Representative] = []

    private let service: CongressService
    /// The Congress the last fetched roster is for (the cached one's isn't kept).
    private var congress: Int?
    private var refresh = NationalRosterRefresh()

    init(service: CongressService = CongressService()) {
        self.service = service
    }

    /// Fetches every current senator nationwide, once per app session — the
    /// roster doesn't change often enough to warrant refetching every time
    /// the map appears — and again while the one on hand is from a Congress
    /// that's no longer sitting (see `NationalRosterRefresh`). Leaves any
    /// cached roster in place on failure (e.g. no API key configured).
    func loadIfNeeded() async {
        // Surface the persisted roster first (decoded off the main thread),
        // then refresh from the API.
        if members.isEmpty, let cached = await Self.loadCacheOffMain(), members.isEmpty { members = cached }
        let now = service.today()
        // A cached roster's Congress isn't kept; count it as the sitting one,
        // so it's refreshed once a session as before.
        let onHand = members.isEmpty ? nil : (congress ?? CongressService.congress(on: now))
        guard refresh.shouldFetch(rosterCongress: onHand, now: now) else { return }
        refresh.lastAttempt = now
        guard let fetched = try? await service.currentSenateRoster(), !fetched.members.isEmpty else { return }
        members = fetched.members
        congress = fetched.congress
        Self.saveCache(fetched.members)
    }

    /// The (up to) two senators representing a state, identified by its
    /// two-letter postal code (e.g. "CA"), ordered most senior first.
    func senators(forState state: String) -> [Representative] {
        members
            .filter { $0.state == state }
            .sorted { $0.tenureStart < $1.tenureStart }
    }

    // MARK: - Cache

    nonisolated private static let cacheKey = "cachedNationalSenateMembers"

    /// Persists the roster on disk so it's available immediately (and offline)
    /// on the next launch, without waiting on a fresh fetch.
    private static func saveCache(_ members: [Representative]) {
        if let data = try? JSONEncoder().encode(members) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    nonisolated private static func loadCache() -> [Representative]? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode([Representative].self, from: data)
    }

    /// Decodes the cached roster on a background task so the JSON parse never
    /// blocks the main thread during launch prefetch.
    private static func loadCacheOffMain() async -> [Representative]? {
        await Task.detached(priority: .utility) { loadCache() }.value
    }
}
