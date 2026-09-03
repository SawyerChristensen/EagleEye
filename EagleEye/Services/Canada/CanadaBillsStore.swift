//
//  CanadaBillsStore.swift
//  EagleEye
//
//  Loads and holds LEGISinfo's recent-bill list for `CanadaBillsFeedView`,
//  mirroring `UKBillsStore` / `StateBillsStore`'s load/error handling: fetched
//  on demand, no on-disk cache — the feed is cheap to refetch and this is
//  scaffolding for the Canada expansion (see `docs/InternationalExpansion.md`),
//  not yet a shipped surface.
//

import Foundation
import Observation

@MainActor
@Observable
final class CanadaBillsStore {
    private(set) var bills: [CanadaBill] = []
    private(set) var isLoading = false
    /// A user-facing note when the feed failed to load (e.g. LEGISinfo was
    /// unreachable or returned an error status).
    private(set) var statusMessage: String?

    private let service: CanadaParliamentService

    init(service: CanadaParliamentService = CanadaParliamentService()) {
        self.service = service
    }

    /// Loads the most recently active bills before Parliament, most-recent
    /// event first (the order `CanadaParliamentService` returns them in).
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

    /// Fetches full detail (including the legislative summary the feed rows lack)
    /// for one bill. Returns `nil` on failure, leaving the caller to fall back
    /// to the feed-row data it already holds.
    func detail(for bill: CanadaBill) async -> CanadaBill? {
        do {
            return try await service.billDetail(
                number: bill.number,
                parliament: bill.parliamentNumber,
                session: bill.sessionNumber
            )
        } catch {
            return nil
        }
    }
}
