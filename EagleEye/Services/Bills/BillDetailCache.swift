//
//  BillDetailCache.swift
//  EagleEye
//
//  Caches a bill's full detail and roll-call vote outcome to disk, keyed by its
//  congress/type/number identifiers, so a bill reached from a representative's
//  profile (or reopened) still shows its detail and votes offline once it has
//  been fetched once.
//

import Foundation

enum BillDetailCache {
    private static let billsKey = "cachedBillDetailsByReference"
    private static let votesKey = "cachedBillVoteOutcomes"
    private static let timelinesKey = "cachedBillTimelines"
    private static let sponsorshipsKey = "cachedBillSponsorships"

    private static func key(congress: Int, type: String, number: String) -> String {
        "\(congress)-\(type.uppercased())-\(number)"
    }

    // MARK: - Bill detail

    static func cachedBill(for reference: LegislationRef) -> Bill? {
        guard let congress = reference.congress,
              let type = reference.type, !type.isEmpty,
              let number = reference.number, !number.isEmpty else {
            return nil
        }
        return load(billsKey, as: [String: Bill].self)?[key(congress: congress, type: type, number: number)]
    }

    static func cacheBill(_ bill: Bill, for reference: LegislationRef) {
        guard let congress = reference.congress,
              let type = reference.type, !type.isEmpty,
              let number = reference.number, !number.isEmpty else {
            return
        }
        var cache = load(billsKey, as: [String: Bill].self) ?? [:]
        cache[key(congress: congress, type: type, number: number)] = bill
        save(cache, forKey: billsKey)
    }

    // MARK: - Vote outcome

    static func cachedVoteOutcome(congress: Int, type: String, number: String) -> BillVoteOutcome? {
        load(votesKey, as: [String: BillVoteOutcome].self)?[key(congress: congress, type: type, number: number)]
    }

    static func cacheVoteOutcome(_ outcome: BillVoteOutcome, congress: Int, type: String, number: String) {
        var cache = load(votesKey, as: [String: BillVoteOutcome].self) ?? [:]
        cache[key(congress: congress, type: type, number: number)] = outcome
        save(cache, forKey: votesKey)
    }

    // MARK: - Timeline

    static func cachedTimeline(congress: Int, type: String, number: String) -> BillTimeline? {
        load(timelinesKey, as: [String: BillTimeline].self)?[key(congress: congress, type: type, number: number)]
    }

    static func cacheTimeline(_ timeline: BillTimeline, congress: Int, type: String, number: String) {
        var cache = load(timelinesKey, as: [String: BillTimeline].self) ?? [:]
        cache[key(congress: congress, type: type, number: number)] = timeline
        save(cache, forKey: timelinesKey)
    }

    // MARK: - Sponsorship

    static func cachedSponsorship(congress: Int, type: String, number: String) -> BillSponsorship? {
        load(sponsorshipsKey, as: [String: BillSponsorship].self)?[key(congress: congress, type: type, number: number)]
    }

    static func cacheSponsorship(_ sponsorship: BillSponsorship, congress: Int, type: String, number: String) {
        var cache = load(sponsorshipsKey, as: [String: BillSponsorship].self) ?? [:]
        cache[key(congress: congress, type: type, number: number)] = sponsorship
        save(cache, forKey: sponsorshipsKey)
    }

    // MARK: - Storage

    /// Decoded dictionaries, kept in memory after their first read. Each store
    /// is one JSON blob — the vote store carries a full member roster per bill —
    /// so decoding it afresh on every lookup got expensive once alignment
    /// scoring started asking for several bills per member per render.
    private static let memo = Memo()

    private final class Memo: @unchecked Sendable {
        private let lock = NSLock()
        private var decoded: [String: Any] = [:]

        func value<T>(for key: String, as type: T.Type) -> T? {
            lock.lock(); defer { lock.unlock() }
            return decoded[key] as? T
        }

        func set(_ value: Any, for key: String) {
            lock.lock(); defer { lock.unlock() }
            decoded[key] = value
        }
    }

    private static func load<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        if let cached = memo.value(for: key, as: type) { return cached }
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(T.self, from: data) else { return nil }
        memo.set(value, for: key)
        return value
    }

    private static func save<T: Encodable>(_ value: T, forKey key: String) {
        memo.set(value, for: key)
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
