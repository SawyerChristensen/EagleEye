//
//  StateLegislatorsStore.swift
//  EagleEye
//
//  Loads and holds a single state's legislature roster for
//  `StateLegislatorsView`, mirroring `RepresentativesStore`'s load/error
//  handling but scoped to one state fetched on demand (no location
//  resolution, no on-disk cache — the roster is cheap to refetch and behind
//  the Politica+ gate, so it isn't worth persisting).
//

import Foundation
import Observation

@MainActor
@Observable
final class StateLegislatorsStore {
    private(set) var legislators: [StateLegislator] = []
    private(set) var isLoading = false
    /// A user-facing note when the roster failed to load (e.g. no API key
    /// configured, or LegiScan has no session on file for this state).
    private(set) var statusMessage: String?

    private let service: StateLegislatorService

    init(service: StateLegislatorService = StateLegislatorService()) {
        self.service = service
    }

    /// Loads the given two-letter state's current legislature roster.
    func load(forState state: String) async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }

        do {
            legislators = try await service.legislators(forState: state)
        } catch {
            legislators = []
            statusMessage = error.localizedDescription
        }
    }
}
