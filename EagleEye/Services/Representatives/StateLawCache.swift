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
