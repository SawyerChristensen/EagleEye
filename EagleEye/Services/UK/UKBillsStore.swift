//
//  UKBillsStore.swift
//  EagleEye
//
//  Loads and holds the UK Parliament's recent bill list for `UKBillsFeedView`,
//  mirroring `UKMembersStore` / `StateBillsStore`'s load/error handling:
//  fetched on demand, no on-disk cache — the feed is cheap to refetch and this
//  is scaffolding for the UK expansion (see `docs/InternationalExpansion.md`),
//  not yet a shipped surface.
//

import Foundation
import Observation

@MainActor
@Observable
final class UKBillsStore {
    private(set) var bills: [UKBill] = []
    private(set) var isLoading = false
    /// A user-facing note when the feed failed to load (e.g. the Parliament
    /// API was unreachable or returned an error status).
    private(set) var statusMessage: String?

    private let service: UKParliamentService

    init(service: UKParliamentService = UKParliamentService()) {
        self.service = service
    }

    /// Loads the most recently updated bills before Parliament, most-recent
    /// first (the order `bills-api` returns them in).
    func load() async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }

        do {
            bills = try await service.recentBills()
        } catch {
            bills = []
            statusMessage = error.localizedDescription
        }
    }

    /// Fetches full detail (including the long-title summary the feed rows lack)
    /// for one bill. Returns `nil` on failure, leaving the caller to fall back
    /// to the feed-row data it already holds.
    func detail(for bill: UKBill) async -> UKBill? {
        do {
            return try await service.billDetail(id: bill.parliamentID)
        } catch {
            return nil
        }
    }
}
