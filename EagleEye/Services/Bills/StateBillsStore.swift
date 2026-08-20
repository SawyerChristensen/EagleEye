//
//  StateBillsStore.swift
//  EagleEye
//
//  Loads and holds a single state's current-session bill list for
//  `StateBillsFeedView`, mirroring `StateLegislatorsStore`'s load/error
//  handling: fetched on demand, no on-disk cache — the list is cheap to
//  refetch and behind the Politica+ gate, so it isn't worth persisting.
//

import Foundation
import Observation

@MainActor
@Observable
final class StateBillsStore {
    private(set) var bills: [StateBill] = []
    private(set) var isLoading = false
    /// A user-facing note when the feed failed to load (e.g. no API key
    /// configured, or LegiScan has no session on file for this state).
    private(set) var statusMessage: String?

    private let service: LegiScanService

    init(service: LegiScanService = LegiScanService()) {
        self.service = service
    }

    /// Loads the given two-letter state's current session bill list.
    func load(forState state: String) async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }

        do {
            bills = try await service.masterList(forState: state)
        } catch {
            bills = []
            statusMessage = error.localizedDescription
        }
    }
}
