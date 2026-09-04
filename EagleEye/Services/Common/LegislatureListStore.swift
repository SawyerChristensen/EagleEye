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

/// Adopted by a country service's `ServiceError` so the generic
/// `LegislatureListStore` can tell an empty result apart from a build with no
/// API key or a source that does not exist, without knowing the concrete error
/// type. Mirrors the `catch ServiceError.missingAPIKey` split the federal
/// Congress surfaces and `GovernorDetailView` already make.
protocol LegislatureLoadDiagnosable: Error {
    /// No usable API key is configured in this build for the source this feed
    /// needs — retrying cannot help.
    var isMissingAPIKey: Bool { get }
    /// No machine-readable source for this feed exists at all (e.g. there is no
    /// free feed of Australian federal bills-in-progress) — a permanent
    /// condition, distinct from a key that merely hasn't been added.
    var isSourcePermanentlyUnavailable: Bool { get }
}

extension LegislatureLoadDiagnosable {
    var isSourcePermanentlyUnavailable: Bool { false }
}

@MainActor
@Observable
final class LegislatureListStore<Item> {
    private(set) var items: [Item] = []
    private(set) var isLoading = false
    /// A user-facing note when the fetch failed (e.g. the upstream Parliament /
    /// LEGISinfo / Oireachtas source was unreachable or returned an error status).
    /// Set only for `.requestFailed`; `nil` for every other outcome.
    private(set) var statusMessage: String?
    /// Why the last `load` produced no items, so the shared empty states can say
    /// which case it is rather than framing every empty roster / feed as a
    /// failure. Only meaningful when `items` is empty; `nil` there means the
    /// fetch succeeded and the source genuinely returned nothing.
    private(set) var loadFailure: LoadFailure?

    /// The distinguishable non-empty reasons a load can come back with nothing,
    /// mirroring `GovernorDetailView.LawsLoadFailure` /
    /// `StateBillsStore.LoadFailure`.
    enum LoadFailure {
        /// No API key for this source in this build.
        case notConfigured
        /// No machine-readable source for this feed exists at all.
        case sourceUnavailable
        /// A key is present but the request didn't complete.
        case requestFailed
    }

    /// Runs `fetch`, mirroring the old `*Store.load()` bodies: clears the error,
    /// shows the spinner, and on failure empties `items`. A thrown
    /// `LegislatureLoadDiagnosable` is classified into `loadFailure`; any other
    /// error is `.requestFailed` and also surfaces `error.localizedDescription`.
    func load(_ fetch: () async throws -> [Item]) async {
        isLoading = true
        statusMessage = nil
        loadFailure = nil
        defer { isLoading = false }

        do {
            items = try await fetch()
        } catch let error as LegislatureLoadDiagnosable where error.isMissingAPIKey {
            items = []
            loadFailure = .notConfigured
        } catch let error as LegislatureLoadDiagnosable where error.isSourcePermanentlyUnavailable {
            items = []
            loadFailure = .sourceUnavailable
        } catch {
            items = []
            loadFailure = .requestFailed
            statusMessage = error.localizedDescription
        }
    }

    /// One-shot detail fetch that swallows errors — callers fall back to the row
    /// data they already hold. Mirrors the old `*BillsStore.detail(for:)`.
    func detail<T>(_ fetch: () async throws -> T?) async -> T? {
        (try? await fetch()) ?? nil
    }
}
