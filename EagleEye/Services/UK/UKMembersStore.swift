//
//  UKMembersStore.swift
//  EagleEye
//
//  Loads and holds one house of the UK Parliament for `UKMembersView`,
//  mirroring `StateLegislatorsStore`'s load/error handling: fetched on demand,
//  no on-disk cache — the roster is cheap to refetch and this is scaffolding
//  for the UK expansion (see `docs/InternationalExpansion.md`), not yet a
//  shipped surface.
//

import Foundation
import Observation

@MainActor
@Observable
final class UKMembersStore {
    private(set) var members: [UKMember] = []
    private(set) var isLoading = false
    /// A user-facing note when the roster failed to load (e.g. the Parliament
    /// API was unreachable or returned an error status).
    private(set) var statusMessage: String?

    private let service: UKParliamentService

    init(service: UKParliamentService = UKParliamentService()) {
        self.service = service
    }

    /// Loads the current members of the given house, name order as Parliament
    /// returns them.
    func load(house: UKHouse) async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }

        do {
            members = try await service.currentMembers(house: house)
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        } catch {
            members = []
            statusMessage = error.localizedDescription
        }
    }
}
