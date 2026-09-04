//
//  CongressionalDistrictBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

/// Coverage for `Resources/CongressionalDistricts.json` +
/// `BoundaryLoader.loadDistricts()`, mirroring the per-country boundary loader
/// tests: the bundled resource decodes, the seat count reconciles to the 435
/// voting seats (with at-large states carrying a single `district == 0` feature)
/// plus the DC and Puerto Rico delegate seats, no ring is empty, and every
/// district resolves to a real state.
struct CongressionalDistrictBoundaryLoaderTests {

    /// The six single-seat states, each drawn as one at-large (`district == 0`)
    /// feature rather than a numbered district.
    private static let atLargeStates: Set<String> = ["AK", "DE", "ND", "SD", "VT", "WY"]

    @Test func loadsBundledDistrictBoundaries() {
        let districts = BoundaryLoader.loadDistricts()
        // 429 numbered seats + 6 at-large states + DC + PR = 437.
        #expect(districts.count == 437)
    }

    @Test func seatCountReconcilesToTheHouse() {
        let districts = BoundaryLoader.loadDistricts()
        let numbered = districts.filter { ($0.district ?? 0) > 0 }
        let atLarge = districts.filter { $0.district == 0 }
        #expect(numbered.count == 429)
        // Six single-seat states + DC + PR are each an at-large feature.
        #expect(atLarge.count == 8)
        #expect(Set(atLarge.map(\.state)) == Self.atLargeStates.union(["DC", "PR"]))
        // 429 numbered + the 6 at-large *states* = the 435 voting seats.
        #expect(numbered.count + Self.atLargeStates.count == 435)
    }

    @Test func everyDistrictHasNonEmptyGeometry() {
        let districts = BoundaryLoader.loadDistricts()
        for district in districts {
            let hasEmptyRing = district.rings.contains { $0.isEmpty }
            #expect(!district.rings.isEmpty, "\(district.id) has no rings")
            #expect(!hasEmptyRing, "\(district.id) has an empty ring")
            #expect(!district.fillPolygons.isEmpty, "\(district.id) has no drawable polygons")
            #expect(district.fillPolygons.count <= district.rings.count)
        }
    }

    @Test func everyDistrictResolvesToARealState() {
        let stateCodes = Set(BoundaryLoader.loadStates().map(\.state))
        #expect(stateCodes.count == 52)
        let districts = BoundaryLoader.loadDistricts()
        for district in districts {
            let known = stateCodes.contains(district.state)
            #expect(known, "\(district.id) has unknown state \(district.state)")
        }
    }

    /// `id` is the two-digit state FIPS code followed by the two-digit district
    /// number (`"0602"` = California's 2nd), so its prefix must match the state
    /// feature's FIPS `id`.
    @Test func districtIDsAreFourDigitsUniqueAndFIPSPrefixed() {
        let stateFIPS = Dictionary(
            uniqueKeysWithValues: BoundaryLoader.loadStates().map { ($0.state, $0.id) }
        )
        let districts = BoundaryLoader.loadDistricts()
        let ids = districts.map(\.id)
        #expect(Set(ids).count == ids.count)
        for district in districts {
            let allDigits = district.id.allSatisfy(\.isNumber)
            let prefixMatchesState = String(district.id.prefix(2)) == stateFIPS[district.state]
            #expect(district.id.count == 4, "district id \(district.id) is not four digits")
            #expect(allDigits, "district id \(district.id) is not numeric")
            #expect(prefixMatchesState,
                    "\(district.id) prefix does not match \(district.state)'s FIPS code")
        }
    }

    @Test func atLargeStatesHaveExactlyOneAtLargeFeature() {
        let districts = BoundaryLoader.loadDistricts()
        for code in Self.atLargeStates {
            let forState = districts.filter { $0.state == code }
            #expect(forState.count == 1, "\(code) should be a single at-large seat")
            #expect(forState.first?.district == 0, "\(code)'s only seat should be at-large")
        }
    }

    @Test func noDuplicateStateDistrictPairs() {
        let districts = BoundaryLoader.loadDistricts()
        let pairs = districts.map { "\($0.state)-\($0.district ?? 0)" }
        #expect(Set(pairs).count == pairs.count)
    }

    @Test func knownDistrictIsPresentWithPlausibleCentroid() {
        let districts = BoundaryLoader.loadDistricts()
        let californiaSecond = districts.first { $0.id == "0602" }
        #expect(californiaSecond != nil)
        #expect(californiaSecond?.state == "CA")
        #expect(californiaSecond?.district == 2)
        let centroid = californiaSecond?.centroid
        #expect(centroid.map { (32.0 ... 42.5).contains($0.latitude) } == true)
        #expect(centroid.map { (-125.0 ... -114.0).contains($0.longitude) } == true)
    }
}
