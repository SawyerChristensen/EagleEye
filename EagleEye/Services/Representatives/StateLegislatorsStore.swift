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
    /// Why the last `load` produced no roster, so `StateLegislatorsView`'s
    /// empty state can say which of the four it is rather than framing every
    /// empty roster as a failure. Only consulted when `legislators` is empty;
    /// `nil` there means the fetch succeeded and returned no members.
    private(set) var loadFailure: LoadFailure?

    /// The distinguishable non-empty reasons the roster can come back with
    /// nothing, mirroring `GovernorDetailView.LawsLoadFailure`.
    enum LoadFailure {
        /// No LegiScan key in this build — the emptiness is about the build,
        /// not the state.
        case notConfigured
        /// LegiScan has no legislative session on file for this state, so
        /// there is no roster to return (retrying cannot help).
        case noSession
        /// The key is present but the request didn't complete.
        case requestFailed
    }

    private let service: StateLegislatorService

    init(service: StateLegislatorService = StateLegislatorService()) {
        self.service = service
    }

    /// Loads the given two-letter state's current legislature roster.
    func load(forState state: String) async {
        isLoading = true
        loadFailure = nil
        defer { isLoading = false }

        do {
            legislators = try await service.legislators(forState: state)
            loadFailure = nil
        } catch StateLegislatorService.ServiceError.missingAPIKey {
            legislators = []
            loadFailure = .notConfigured
        } catch StateLegislatorService.ServiceError.noSessionFound {
            legislators = []
            loadFailure = .noSession
        } catch {
            legislators = []
            loadFailure = .requestFailed
        }
    }
}
