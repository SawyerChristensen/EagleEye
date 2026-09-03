//
//  IrelandMembersStore.swift
//  EagleEye
//
//  Loads and holds one house of the Oireachtas for `IrelandMembersView`,
//  mirroring `UKMembersStore` / `CanadaMembersStore`'s load/error handling:
//  fetched on demand, no on-disk cache — the roster is cheap to refetch and this
//  is scaffolding for the Ireland expansion (see `docs/InternationalExpansion.md`),
//  not yet a shipped surface.
//

import Foundation
import Observation

@MainActor
@Observable
final class IrelandMembersStore {
    private(set) var members: [IrelandMember] = []
    private(set) var isLoading = false
    /// A user-facing note when the roster failed to load (e.g. the Oireachtas
    /// Open Data API was unreachable or returned an error status).
    private(set) var statusMessage: String?

    private let service: OireachtasService

    init(service: OireachtasService = OireachtasService()) {
        self.service = service
    }

    /// Loads the current members of the given house, surname order as
    /// `OireachtasService` returns them.
    func load(house: IrelandHouse) async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }

        do {
            members = try await service.currentMembers(house: house)
        } catch {
            members = []
            statusMessage = error.localizedDescription
        }
    }
}
