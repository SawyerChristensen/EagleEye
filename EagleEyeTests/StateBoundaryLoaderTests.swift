//
//  StateBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

/// Coverage for `Resources/StateBoundaries.json` + `BoundaryLoader.loadStates()`,
/// mirroring the per-country boundary loader tests (`BrazilStateBoundaryLoaderTests`
/// et al.): the bundled resource decodes, the feature set is the 50 states plus
/// DC and Puerto Rico, no ring is empty, and every feature carries a usable
/// centroid.
struct StateBoundaryLoaderTests {

    /// The 50 states, the District of Columbia, and Puerto Rico — the set the
    /// Census cartographic `cb_2022_us_state_20m` file ships and the app draws.
    private static let expectedStateCodes: Set<String> = [
        "AL", "AK", "AZ", "AR", "CA", "CO", "CT", "DE", "FL", "GA",
        "HI", "ID", "IL", "IN", "IA", "KS", "KY", "LA", "ME", "MD",
        "MA", "MI", "MN", "MS", "MO", "MT", "NE", "NV", "NH", "NJ",
        "NM", "NY", "NC", "ND", "OH", "OK", "OR", "PA", "RI", "SC",
        "SD", "TN", "TX", "UT", "VT", "VA", "WA", "WV", "WI", "WY",
        "DC", "PR",
    ]

    @Test func loadsBundledStateBoundaries() {
        let states = BoundaryLoader.loadStates()
        #expect(states.count == 52)
    }

    @Test func everyStateHasNonEmptyGeometry() {
        let states = BoundaryLoader.loadStates()
        for state in states {
            let hasEmptyRing = state.rings.contains { $0.isEmpty }
            #expect(!state.rings.isEmpty, "\(state.state) has no rings")
            #expect(!hasEmptyRing, "\(state.state) has an empty ring")
            #expect(!state.fillPolygons.isEmpty, "\(state.state) has no drawable polygons")
            // A ring that simplifies below three points is dropped from
            // `fillPolygons`, so there is one polygon per ring at most.
            #expect(state.fillPolygons.count <= state.rings.count)
        }
    }

    @Test func stateCodesAreThe50StatesPlusDCAndPuertoRico() {
        let states = BoundaryLoader.loadStates()
        let codes = states.map(\.state)
        #expect(Set(codes).count == codes.count, "a state code appears more than once")
        #expect(Set(codes) == Self.expectedStateCodes)
    }

    /// `id` is the two-digit state FIPS code (`"06"` California, `"48"` Texas),
    /// which the congressional-district `id`s are prefixed with.
    @Test func stateFeatureIDsAreTwoDigitFIPSAndUnique() {
        let states = BoundaryLoader.loadStates()
        let ids = states.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ids {
            let allDigits = id.allSatisfy(\.isNumber)
            #expect(id.count == 2, "FIPS id \(id) is not two digits")
            #expect(allDigits, "FIPS id \(id) is not numeric")
        }
    }

    /// A state boundary is a whole state, never a district — `district` is nil
    /// for every feature in this file.
    @Test func noStateFeatureCarriesADistrict() {
        let states = BoundaryLoader.loadStates()
        let withDistrict = states.filter { $0.district != nil }
        #expect(withDistrict.isEmpty)
    }

    @Test func knownStateIsPresentWithPlausibleCentroid() {
        let states = BoundaryLoader.loadStates()
        let california = states.first { $0.state == "CA" }
        #expect(california != nil)
        #expect(california?.id == "06")
        let centroid = california?.centroid
        #expect(centroid.map { (32.0 ... 42.5).contains($0.latitude) } == true)
        #expect(centroid.map { (-125.0 ... -114.0).contains($0.longitude) } == true)
    }

    /// Every centroid lands somewhere in the U.S. bounding box (wide enough to
    /// take in Alaska, Hawaii and Puerto Rico).
    @Test func everyCentroidFallsWithinTheUnitedStates() {
        let states = BoundaryLoader.loadStates()
        for state in states {
            let c = state.centroid
            #expect((15.0 ... 72.0).contains(c.latitude), "\(state.state) centroid latitude \(c.latitude)")
            #expect((-180.0 ... -64.0).contains(c.longitude), "\(state.state) centroid longitude \(c.longitude)")
        }
    }
}
