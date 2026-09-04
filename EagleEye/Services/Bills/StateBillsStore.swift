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
    /// Why the last `load` produced no bills, so `StateBillsFeedView`'s empty
    /// state can say which of the three it is rather than framing every empty
    /// feed as a failure. Only consulted when `bills` is empty; `nil` there
    /// means the fetch succeeded and the session genuinely has no bills yet.
    private(set) var loadFailure: LoadFailure?

    /// The distinguishable non-empty reasons the feed can come back with
    /// nothing, mirroring `GovernorDetailView.LawsLoadFailure`.
    enum LoadFailure {
        /// No LegiScan key in this build — the emptiness is about the build,
        /// not the state's legislative record.
        case notConfigured
        /// The key is present but the request didn't complete.
        case requestFailed
    }

    private let service: LegiScanService

    init(service: LegiScanService = LegiScanService()) {
        self.service = service
    }

    /// Loads the given two-letter state's current session bill list.
    func load(forState state: String) async {
        isLoading = true
        loadFailure = nil
        defer { isLoading = false }

        do {
            bills = try await service.masterList(forState: state)
            loadFailure = nil
        } catch LegiScanService.ServiceError.missingAPIKey {
            bills = []
            loadFailure = .notConfigured
        } catch {
            bills = []
            loadFailure = .requestFailed
        }
    }
}
