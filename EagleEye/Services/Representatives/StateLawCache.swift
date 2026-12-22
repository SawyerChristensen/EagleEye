//
//  StateLawCache.swift
//  EagleEye
//
//  Caches each state's LegiScan-sourced "Laws Passed" list to disk, keyed by
//  the governor's two-letter postal code, so `GovernorDetailView` shows a
//  state's laws immediately on repeat visits (and offline) while a fresh
//  fetch runs in the background. Mirrors `BillDetailCache`'s approach.
//

import Foundation

enum StateLawCache {
    private static let key = "cachedStateLawsByState"

    static func cachedLaws(forState state: String) -> [StateLaw]? {
        load()?[state.uppercased()]
    }

    static func cacheLaws(_ laws: [StateLaw], forState state: String) {
        var cache = load() ?? [:]
        cache[state.uppercased()] = laws
        save(cache)
    }

    private static func load() -> [String: [StateLaw]]? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([String: [StateLaw]].self, from: data)
    }

    private static func save(_ cache: [String: [StateLaw]]) {
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// One step down from `StateLawCache`: each LegiScan session's laws, stored
/// with the `session_hash` LegiScan gave for the session when they were read.
/// `LegiScanService.signedLaws` reads several sessions per state, and one
/// that has adjourned seldom changes, so a session's master list (over 12,000
/// bills for Illinois's 2025–26 session) is downloaded again only once its
/// hash moves.
struct LegiScanSessionLawCache {
    var defaults: UserDefaults = .standard

    private static let key = "legiScanSessionLaws"

    private struct Entry: Codable {
        let hash: String
        /// The `limit` the laws were read for: the entry answers any request
        /// up to that size.
        let limit: Int
        let laws: [StateLaw]
    }

    /// The session's laws as stored, if it hasn't changed since and they were
    /// read for at least `limit` laws.
    func laws(forSession id: Int, hash: String, limit: Int) -> [StateLaw]? {
        guard let entry = load()[String(id)], entry.hash == hash, entry.limit >= limit else { return nil }
        return entry.laws
    }

    func store(_ laws: [StateLaw], forSession id: Int, hash: String, limit: Int) {
        var entries = load()
        entries[String(id)] = Entry(hash: hash, limit: limit, laws: laws)
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Self.key)
        }
    }

    private func load() -> [String: Entry] {
        guard let data = defaults.data(forKey: Self.key) else { return [:] }
        return (try? JSONDecoder().decode([String: Entry].self, from: data)) ?? [:]
    }
}
