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
    /// Westminster constituency border geometry for the UK expansion, drawn on
    /// the world map alongside the country outlines — see
    /// `UKConstituencyBoundaryLoader`.
    private(set) var ukConstituencyBoundaries: [UKConstituencyBoundary] = []
    /// Federal electoral district ("riding") border geometry for the Canada
    /// expansion, drawn on the world map alongside the country outlines — see
    /// `CanadaRidingBoundaryLoader`.
    private(set) var canadaRidingBoundaries: [CanadaRidingBoundary] = []
    /// Dáil Éireann constituency border geometry for the Ireland expansion,
    /// drawn on the world map alongside the country outlines — see
    /// `IrelandConstituencyBoundaryLoader`.
    private(set) var irelandConstituencyBoundaries: [IrelandConstituencyBoundary] = []
    /// Commonwealth electoral division ("electorate") border geometry for the
    /// Australia expansion, drawn on the world map alongside the country
    /// outlines — see `AustraliaElectorateBoundaryLoader`.
    private(set) var australiaElectorateBoundaries: [AustraliaElectorateBoundary] = []
    /// Bundestagswahlkreis (federal single-member constituency) border geometry
    /// for the Germany expansion, drawn on the world map alongside the country
    /// outlines — see `GermanyWahlkreisBoundaryLoader`.
    private(set) var germanyWahlkreisBoundaries: [GermanyWahlkreisBoundary] = []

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
        async let ukConstituencies = Task.detached(priority: .utility) {
            UKConstituencyBoundaryLoader.loadConstituenciesCached()
        }.value
        async let canadaRidings = Task.detached(priority: .utility) {
            CanadaRidingBoundaryLoader.loadRidingsCached()
        }.value
        async let irelandConstituencies = Task.detached(priority: .utility) {
            IrelandConstituencyBoundaryLoader.loadConstituenciesCached()
        }.value
        async let australiaElectorates = Task.detached(priority: .utility) {
            AustraliaElectorateBoundaryLoader.loadElectoratesCached()
        }.value
        async let germanyWahlkreise = Task.detached(priority: .utility) {
            GermanyWahlkreisBoundaryLoader.loadWahlkreiseCached()
        }.value
        districtBoundaries = await districts
        stateBoundaries = await states
        countryBoundaries = await countries
        disputedBorders = await disputed
        ukConstituencyBoundaries = await ukConstituencies
        canadaRidingBoundaries = await canadaRidings
        irelandConstituencyBoundaries = await irelandConstituencies
        australiaElectorateBoundaries = await australiaElectorates
        germanyWahlkreisBoundaries = await germanyWahlkreise
    }
}
