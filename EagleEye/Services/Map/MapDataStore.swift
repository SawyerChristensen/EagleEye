//
//  MapDataStore.swift
//  EagleEye
//
//  Owns the district map's heavyweight data — the state/district boundary
//  geometry and the nationwide House/Senate rosters — so it can be prefetched
//  and cached before the user ever opens the Map tab, and shared with
//  `DistrictMapView` rather than reloaded each time the tab appears.
//

import Foundation
import Observation

/// Holds the map's boundary geometry and national rosters, hoisted out of
/// `DistrictMapView` so `ContentView` can warm them in the background while the
/// user reads the home feed. Once prefetched, opening the Map tab is instant.
@MainActor
@Observable
final class MapDataStore {
    private(set) var stateBoundaries: [MapBoundary] = []
    private(set) var districtBoundaries: [MapBoundary] = []
    /// World country border geometry for the Politica+ "other countries" map
    /// overlay — see `CountryBoundaryLoader`.
    private(set) var countryBoundaries: [CountryBoundary] = []
    /// Disputed border lines drawn on top of `countryBoundaries`, gated
    /// alongside them — see `DisputedBorderLoader`.
    private(set) var disputedBorders: [DisputedBorder] = []

    /// Every bundled world-map electoral subdivision layer (UK constituencies,
    /// Canadian ridings, Dáil constituencies, Australian electorates, German
    /// Wahlkreise), keyed by `SubdivisionLayerKind`, all drawn on the
    /// world-zoom map alongside the country outlines and behind the same
    /// Politica+ gate. Loaded together in `loadBoundariesIfNeeded` from
    /// `subdivisionLoaders`; every value conforms to `SubdivisionBoundary` so
    /// `DistrictMapRepresentable` can drive the overlay build / renderer /
    /// hit-test / detail sheet off one abstraction instead of five copies.
    private(set) var subdivisionBoundaries: [SubdivisionLayerKind: [any SubdivisionBoundary]] = [:]

    /// One loader per `SubdivisionLayerKind`, each returning that layer's
    /// bundled, simplified, disk-cached geometry. Adding a country is a case in
    /// `SubdivisionLayerKind` plus a line here.
    private static let subdivisionLoaders: [(kind: SubdivisionLayerKind, load: @Sendable () -> [any SubdivisionBoundary])] = [
        (.ukConstituency, { UKConstituencyBoundaryLoader.loadConstituenciesCached() }),
        (.canadaRiding, { CanadaRidingBoundaryLoader.loadRidingsCached() }),
        (.irelandConstituency, { IrelandConstituencyBoundaryLoader.loadConstituenciesCached() }),
        (.australiaElectorate, { AustraliaElectorateBoundaryLoader.loadElectoratesCached() }),
        (.germanyWahlkreis, { GermanyWahlkreisBoundaryLoader.loadWahlkreiseCached() }),
    ]

    // MARK: Typed subdivision accessors
    //
    // Thin typed views over `subdivisionBoundaries`, kept while
    // `DistrictMapView` / `DistrictMapRepresentable` still take per-country
    // arrays. Removed once those are driven off `SubdivisionBoundary` too (see
    // the "Collapse the five per-country world-map subdivision overlay layers"
    // task).

    /// Westminster constituency border geometry for the UK expansion — see
    /// `UKConstituencyBoundaryLoader`.
    var ukConstituencyBoundaries: [UKConstituencyBoundary] {
        subdivisionBoundaries[.ukConstituency] as? [UKConstituencyBoundary] ?? []
    }
    /// Federal electoral district ("riding") border geometry for the Canada
    /// expansion — see `CanadaRidingBoundaryLoader`.
    var canadaRidingBoundaries: [CanadaRidingBoundary] {
        subdivisionBoundaries[.canadaRiding] as? [CanadaRidingBoundary] ?? []
    }
    /// Dáil Éireann constituency border geometry for the Ireland expansion —
    /// see `IrelandConstituencyBoundaryLoader`.
    var irelandConstituencyBoundaries: [IrelandConstituencyBoundary] {
        subdivisionBoundaries[.irelandConstituency] as? [IrelandConstituencyBoundary] ?? []
    }
    /// Commonwealth electoral division ("electorate") border geometry for the
    /// Australia expansion — see `AustraliaElectorateBoundaryLoader`.
    var australiaElectorateBoundaries: [AustraliaElectorateBoundary] {
        subdivisionBoundaries[.australiaElectorate] as? [AustraliaElectorateBoundary] ?? []
    }
    /// Bundestagswahlkreis (federal single-member constituency) border geometry
    /// for the Germany expansion — see `GermanyWahlkreisBoundaryLoader`.
    var germanyWahlkreisBoundaries: [GermanyWahlkreisBoundary] {
        subdivisionBoundaries[.germanyWahlkreis] as? [GermanyWahlkreisBoundary] ?? []
    }

    /// Every current House member nationwide (party colors for each district).
    let nationalHouseDirectory = NationalHouseDirectory()
    /// Every current senator nationwide (for the state-level detail sheet).
    let nationalSenateDirectory = NationalSenateDirectory()

    /// Loads boundaries and rosters if they aren't already in memory. Safe to
    /// call repeatedly: the boundary load is guarded by `isEmpty`, and each
    /// directory's `loadIfNeeded()` no-ops once populated. The heavy boundary
    /// parsing runs on a detached `.utility` task so it never touches the main
    /// thread; the rosters decode their cache off-main too.
    func prefetch() async {
        await loadBoundariesIfNeeded()
        // Rosters fetch concurrently; each shows its cached copy first, then
        // refreshes from the API.
        async let house: Void = nationalHouseDirectory.loadIfNeeded()
        async let senate: Void = nationalSenateDirectory.loadIfNeeded()
        _ = await (house, senate)
    }

    private func loadBoundariesIfNeeded() async {
        guard districtBoundaries.isEmpty, stateBoundaries.isEmpty else { return }
        // Parse + simplify (or decode the persisted thinned geometry) off the
        // main thread at background-fill priority.
        async let districts = Task.detached(priority: .utility) {
            BoundaryLoader.loadDistrictsCached()
        }.value
        async let states = Task.detached(priority: .utility) {
            BoundaryLoader.loadStatesCached()
        }.value
        async let countries = Task.detached(priority: .utility) {
            CountryBoundaryLoader.loadCountriesCached()
        }.value
        async let disputed = Task.detached(priority: .utility) {
            DisputedBorderLoader.loadDisputedBorders()
        }.value
        // The five world-map subdivision layers load together in one detached
        // task, iterating `subdivisionLoaders` — a country is a line in that
        // array rather than another `async let` here. Each loader is
        // disk-cache-backed after the first launch, so this loop is a fast
        // JSON decode on every run but the first.
        let loaders = MapDataStore.subdivisionLoaders
        async let subdivisions = Task.detached(priority: .utility) { () -> [SubdivisionLayerKind: [any SubdivisionBoundary]] in
            var result: [SubdivisionLayerKind: [any SubdivisionBoundary]] = [:]
            for entry in loaders {
                result[entry.kind] = entry.load()
            }
            return result
        }.value
        districtBoundaries = await districts
        stateBoundaries = await states
        countryBoundaries = await countries
        disputedBorders = await disputed
        subdivisionBoundaries = await subdivisions
    }
}
