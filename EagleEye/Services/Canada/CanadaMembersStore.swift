//
//  CanadaMembersStore.swift
//  EagleEye
//
//  Loads and holds the current House of Commons roster for
//  `CanadaMembersView`, mirroring `UKMembersStore` / `StateLegislatorsStore`'s
//  load/error handling: fetched on demand, no on-disk cache — the roster is
//  cheap to refetch and this is scaffolding for the Canada expansion (see
//  `docs/InternationalExpansion.md`), not yet a shipped surface.
//

import Foundation
import Observation

@MainActor
@Observable
final class CanadaMembersStore {
    private(set) var members: [CanadaMember] = []
    private(set) var isLoading = false
    /// A user-facing note when the roster failed to load (e.g. the Parliament
    /// of Canada data source was unreachable or returned an error status).
    private(set) var statusMessage: String?

    private let service: CanadaParliamentService

    init(service: CanadaParliamentService = CanadaParliamentService()) {
        self.service = service
    }

    /// Loads the current sitting Members of the House of Commons, surname order
    /// as `CanadaParliamentService` returns them.
    func load() async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }

        do {
            members = try await service.currentMembers()
        } catch {
            members = []
            statusMessage = error.localizedDescription
        }
    }
}
