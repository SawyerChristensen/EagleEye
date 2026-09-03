//
//  LegislatureListStore.swift
//  EagleEye
//
//  One generic "remote list" holder shared by the international legislature
//  surfaces (UK / Canada / Ireland members rosters and bill feeds), replacing
//  the per-country `*MembersStore` / `*BillsStore` near-copies. Every one of
//  those stores varied only in *which async call fills the array*, so that call
//  is injected as a closure at load time and the observable load/error plumbing
//  lives here once. See `docs/InternationalLegislatureSharedComponents.md`.
//

import Foundation
import Observation

@MainActor
@Observable
final class LegislatureListStore<Item> {
    private(set) var items: [Item] = []
    private(set) var isLoading = false
    /// A user-facing note when the fetch failed (e.g. the upstream Parliament /
    /// LEGISinfo / Oireachtas source was unreachable or returned an error status).
    private(set) var statusMessage: String?

    /// Runs `fetch`, mirroring the old `*Store.load()` bodies: clears the error,
    /// shows the spinner, and on failure empties `items` and surfaces
    /// `error.localizedDescription`.
    func load(_ fetch: () async throws -> [Item]) async {
        isLoading = true
        statusMessage = nil
        defer { isLoading = false }

        do {
            items = try await fetch()
        } catch {
            items = []
            statusMessage = error.localizedDescription
        }
    }

    /// One-shot detail fetch that swallows errors — callers fall back to the row
    /// data they already hold. Mirrors the old `*BillsStore.detail(for:)`.
    func detail<T>(_ fetch: () async throws -> T?) async -> T? {
        (try? await fetch()) ?? nil
    }
}
