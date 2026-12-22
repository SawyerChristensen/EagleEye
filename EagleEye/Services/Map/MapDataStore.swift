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
import MapKit
import Observation

/// Holds the map's boundary geometry and national rosters, hoisted out of
/// `DistrictMapView` so `ContentView` can warm them in the background while the
/// user reads the home feed. Once prefetched, opening the Map tab is instant.
@MainActor
@Observable
final class MapDataStore {
    private(set) var stateBoundaries: [MapBoundary] = []
    private(set) var districtBoundaries: [MapBoundary] = []
    /// The Congress whose House map `districtBoundaries` is: the one the House
    /// roster is for (see `CongressionalDistrictMap.edition(forRosterOf:)`).
    private(set) var districtMapCongress: Int?
    /// The map being loaded off the main thread, if one is.
    private var loadingDistrictMapCongress: Int?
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
        (.brazilState, { BrazilStateBoundaryLoader.loadStatesCached() }),
        (.netherlandsProvince, { NetherlandsProvinceBoundaryLoader.loadProvincesCached() }),
        (.swedenConstituency, { SwedenConstituencyBoundaryLoader.loadConstituenciesCached() }),
        (.norwayCounty, { NorwayCountyBoundaryLoader.loadCountiesCached() }),
        (.franceConstituency, { FranceConstituencyBoundaryLoader.loadConstituenciesCached() }),
    ]

    /// Every current House member nationwide (party colors for each district).
    let nationalHouseDirectory: NationalHouseDirectory

    /// Every current senator nationwide (for the state-level detail sheet).
    let nationalSenateDirectory: NationalSenateDirectory

    init(nationalHouseDirectory: NationalHouseDirectory? = nil, nationalSenateDirectory: NationalSenateDirectory? = nil) {
        self.nationalHouseDirectory = nationalHouseDirectory ?? NationalHouseDirectory()
        self.nationalSenateDirectory = nationalSenateDirectory ?? NationalSenateDirectory()
    }

    /// The House members to pair with `districtBoundaries`, by district
    /// number. Empty for the moment it takes to load the right map after the
    /// roster moves to another Congress, so no district is ever paired with a
    /// member elected on other lines.
    var houseMembersOnDistrictMap: [Representative] {
        guard let congress = nationalHouseDirectory.congress,
              districtMapCongress == CongressionalDistrictMap.edition(forRosterOf: congress) else { return [] }
        return nationalHouseDirectory.members
    }

    /// The drawn district `coordinate` falls in, if any.
    func district(at coordinate: CLLocationCoordinate2D) -> MapBoundary? {
        let point = MKMapPoint(coordinate)
        return districtBoundaries.first { $0.boundingBox.contains(point) && $0.contains(coordinate) }
    }

    /// The House member who holds a drawn district, if the roster for that
    /// district's Congress lists one.
    func houseMember(for boundary: MapBoundary) -> Representative? {
        let key = DistrictMapView.districtKey(state: boundary.state, district: boundary.district)
        return houseMembersOnDistrictMap.first {
            DistrictMapView.districtKey(state: $0.state, district: $0.district) == key
        }
    }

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
        await matchDistrictMapToHouseRoster()
    }

    /// Loads the House map for the Congress the roster is for, if that isn't
    /// the one drawn already: the 119th's lines until the 120th's members are
    /// listed, the 120th's after. With no roster yet, the Congress in session.
    func matchDistrictMapToHouseRoster() async {
        let rosterCongress = nationalHouseDirectory.congress ?? CongressService.currentCongress
        let edition = CongressionalDistrictMap.edition(forRosterOf: rosterCongress)
        guard edition != districtMapCongress, edition != loadingDistrictMapCongress else { return }
        loadingDistrictMapCongress = edition
        let boundaries = await Task.detached(priority: .utility) {
            BoundaryLoader.loadDistrictsCached(congress: edition)
        }.value
        // Another roster may have asked for another map while this one loaded.
        guard loadingDistrictMapCongress == edition else { return }
        loadingDistrictMapCongress = nil
        districtBoundaries = boundaries
        districtMapCongress = edition
    }

    private func loadBoundariesIfNeeded() async {
        guard districtBoundaries.isEmpty, stateBoundaries.isEmpty else { return }
        // The saved roster says which Congress's district lines to load; it
        // decodes off the main thread alongside the other layers.
        async let districts: Void = loadDistrictMapForCachedRoster()
        // Parse + simplify (or decode the persisted thinned geometry) off the
        // main thread at background-fill priority.
        async let states = Task.detached(priority: .utility) {
            BoundaryLoader.loadStatesCached()
        }.value
        // Parked for this release (owner, 2026-12-22): the world map is off
        // (`DistrictMapView.showWorldMap`), so its layers aren't loaded, and
        // Release builds leave their JSON out of the app
        // (`EXCLUDED_SOURCE_FILE_NAMES` on the Politica target). Restore both
        // together, along with the assignments below: a loader that finds no
        // file saves an empty layer to its disk cache and reuses it from then on.
        // async let countries = Task.detached(priority: .utility) {
        //     CountryBoundaryLoader.loadCountriesCached()
        // }.value
        // async let disputed = Task.detached(priority: .utility) {
        //     DisputedBorderLoader.loadDisputedBorders()
        // }.value
        // // The five world-map subdivision layers load together in one detached
        // // task, iterating `subdivisionLoaders` — a country is a line in that
        // // array rather than another `async let` here. Each loader is
        // // disk-cache-backed after the first launch, so this loop is a fast
        // // JSON decode on every run but the first.
        // let loaders = MapDataStore.subdivisionLoaders
        // async let subdivisions = Task.detached(priority: .utility) { () -> [SubdivisionLayerKind: [any SubdivisionBoundary]] in
        //     var result: [SubdivisionLayerKind: [any SubdivisionBoundary]] = [:]
        //     for entry in loaders {
        //         result[entry.kind] = entry.load()
        //     }
        //     return result
        // }.value
        await districts
        stateBoundaries = await states
        // countryBoundaries = await countries
        // disputedBorders = await disputed
        // subdivisionBoundaries = await subdivisions
    }

    private func loadDistrictMapForCachedRoster() async {
        await nationalHouseDirectory.restoreCachedRoster()
        await matchDistrictMapToHouseRoster()
    }
}
