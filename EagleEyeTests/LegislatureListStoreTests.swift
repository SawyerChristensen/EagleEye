//
//  LegislatureListStoreTests.swift
//  EagleEyeTests
//
//  Direct coverage for the shared generic `LegislatureListStore<Item>`
//  (`Services/Common/`) — the load holder behind every international members
//  roster and bill feed. Injects a fake fetch closure and a fake
//  `LegislatureLoadDiagnosable` error and pins every `load(_:)` outcome:
//
//    • success populates `items` and leaves `loadFailure` / `statusMessage` nil;
//    • `isMissingAPIKey` → `.notConfigured` (and wins when both flags are set);
//    • `isSourcePermanentlyUnavailable` → `.sourceUnavailable`;
//    • a diagnosable error with neither flag, and any other throw → `.requestFailed`
//      with `statusMessage == error.localizedDescription`;
//    • a failed refresh empties `items` — the deliberate divergence from
//      `RepresentativesStore` / `StateBillsStore`, which retain their cache;
//    • `isLoading` is true during the fetch and clears via the `defer`, even on throw;
//    • `detail(_:)` returns the value on success and `nil` on a throw or a nil result.
//

import Testing
import Foundation
@testable import Politica

@MainActor
struct LegislatureListStoreTests {

    // MARK: - Test doubles

    /// A `LegislatureLoadDiagnosable` whose two classification flags are set per
    /// case, so `load` can be steered down each `catch`.
    private struct DiagnosableError: LegislatureLoadDiagnosable {
        var isMissingAPIKey = false
        var isSourcePermanentlyUnavailable = false
    }

    /// A plain error with a stable `localizedDescription`, for the
    /// "any other throw" path.
    private struct GenericError: LocalizedError {
        var errorDescription: String? { "upstream Parliament feed was unreachable" }
    }

    // MARK: - Success

    @Test func successPopulatesItemsAndLeavesNoFailure() async {
        let store = LegislatureListStore<Int>()
        await store.load { [1, 2, 3] }

        #expect(store.items == [1, 2, 3])
        #expect(store.loadFailure == nil)
        #expect(store.statusMessage == nil)
        #expect(store.isLoading == false)
    }

    // MARK: - Diagnosable classification

    @Test func missingAPIKeyMapsToNotConfigured() async {
        let store = LegislatureListStore<Int>()
        await store.load { throw DiagnosableError(isMissingAPIKey: true) }

        #expect(store.items.isEmpty)
        #expect(store.loadFailure == .notConfigured)
        #expect(store.statusMessage == nil)
    }

    @Test func sourcePermanentlyUnavailableMapsToSourceUnavailable() async {
        let store = LegislatureListStore<Int>()
        await store.load { throw DiagnosableError(isSourcePermanentlyUnavailable: true) }

        #expect(store.items.isEmpty)
        #expect(store.loadFailure == .sourceUnavailable)
        #expect(store.statusMessage == nil)
    }

    @Test func missingAPIKeyWinsWhenBothFlagsAreSet() async {
        let store = LegislatureListStore<Int>()
        await store.load {
            throw DiagnosableError(isMissingAPIKey: true, isSourcePermanentlyUnavailable: true)
        }

        #expect(store.loadFailure == .notConfigured)
        #expect(store.statusMessage == nil)
    }

    @Test func diagnosableWithNeitherFlagFallsThroughToRequestFailed() async {
        let store = LegislatureListStore<Int>()
        let error = DiagnosableError()
        await store.load { throw error }

        #expect(store.items.isEmpty)
        #expect(store.loadFailure == .requestFailed)
        #expect(store.statusMessage == error.localizedDescription)
    }

    // MARK: - Generic throw

    @Test func anyOtherThrowIsRequestFailedWithLocalizedDescription() async {
        let store = LegislatureListStore<Int>()
        let error = GenericError()
        await store.load { throw error }

        #expect(store.items.isEmpty)
        #expect(store.loadFailure == .requestFailed)
        #expect(store.statusMessage == error.localizedDescription)
        #expect(store.statusMessage == "upstream Parliament feed was unreachable")
    }

    // MARK: - Refresh semantics

    @Test func aFailedRefreshEmptiesItems() async {
        let store = LegislatureListStore<Int>()
        await store.load { [1, 2, 3] }
        #expect(store.items == [1, 2, 3])

        // Deliberate divergence from RepresentativesStore / StateBillsStore,
        // which retain their cached list across a failed refresh.
        await store.load { throw GenericError() }
        #expect(store.items.isEmpty)
        #expect(store.loadFailure == .requestFailed)
    }

    @Test func aSuccessfulRefreshClearsAPriorFailure() async {
        let store = LegislatureListStore<Int>()
        await store.load { throw DiagnosableError(isMissingAPIKey: true) }
        #expect(store.loadFailure == .notConfigured)

        await store.load { [7] }
        #expect(store.items == [7])
        #expect(store.loadFailure == nil)
        #expect(store.statusMessage == nil)
    }

    // MARK: - isLoading

    @Test func isLoadingIsTrueDuringFetchAndClearsViaDefer() async {
        let store = LegislatureListStore<Int>()
        var observedDuringFetch = false
        await store.load { () async throws -> [Int] in
            observedDuringFetch = store.isLoading
            return [1]
        }

        #expect(observedDuringFetch)
        #expect(store.isLoading == false)
    }

    @Test func isLoadingClearsEvenWhenFetchThrows() async {
        let store = LegislatureListStore<Int>()
        await store.load { () async throws -> [Int] in throw GenericError() }

        #expect(store.isLoading == false)
    }

    // MARK: - detail(_:)

    @Test func detailReturnsTheFetchedValueOnSuccess() async {
        let store = LegislatureListStore<Int>()
        let value = await store.detail { () async throws -> String? in "hello" }

        #expect(value == "hello")
    }

    @Test func detailReturnsNilWhenFetchThrows() async {
        let store = LegislatureListStore<Int>()
        let value = await store.detail { () async throws -> String? in throw GenericError() }

        #expect(value == nil)
    }

    @Test func detailReturnsNilWhenFetchReturnsNil() async {
        let store = LegislatureListStore<Int>()
        let value = await store.detail { () async throws -> String? in nil }

        #expect(value == nil)
    }
}
