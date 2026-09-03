//
//  IrelandBillsStore.swift
//  EagleEye
//
//  Loads and holds the Oireachtas' recent-bill list for `IrelandBillsFeedView`,
//  mirroring `UKBillsStore` / `CanadaBillsStore`'s load/error handling: fetched
//  on demand, no on-disk cache — the feed is cheap to refetch and this is
//  scaffolding for the Ireland expansion (see `docs/InternationalExpansion.md`),
//  not yet a shipped surface.
//

import Foundation
import Observation

@MainActor
@Observable
final class IrelandBillsStore {
    private(set) var bills: [IrelandBill] = []
    private(set) var isLoading = false
    /// A user-facing note when the feed failed to load (e.g. the Oireachtas Open
    /// Data API was unreachable or returned an error status).
    private(set) var statusMessage: String?

    private let service: OireachtasService

    init(service: OireachtasService = OireachtasService()) {
        self.service = service
    }

    /// Loads the most recently updated bills before the Oireachtas, most-recent
    /// first (the order `OireachtasService` returns them in).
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
    func detail(for bill: IrelandBill) async -> IrelandBill? {
        do {
            return try await service.billDetail(year: bill.billYear, number: bill.billNo)
        } catch {
            return nil
        }
    }
}
