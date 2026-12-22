//
//  BundledDistrictLookupTests.swift
//  EagleEyeTests
//
//  The on-device district lookup: right where the bundled lines are certain,
//  silent where they aren't. Expected districts are the Census Bureau's own
//  (TIGERweb, read 2026-12-22).
//

import CoreLocation
import Testing
@testable import Politica

struct BundledDistrictLookupTests {
    /// Two districts side by side, split at longitude -100; the second has a
    /// hole.
    private let pair: [BoundaryLoader.DistrictLines] = {
        func box(_ west: Double, _ east: Double, _ south: Double, _ north: Double) -> [CLLocationCoordinate2D] {
            [(south, west), (south, east), (north, east), (north, west)].map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
        }
        return [
            .init(district: 1, rings: [box(-101, -100, 40, 41)]),
            .init(district: 2, rings: [box(-100, -99, 40, 41), box(-99.7, -99.3, 40.3, 40.7)]),
        ]
    }()

    private func at(_ latitude: Double, _ longitude: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    @Test func answersWellInsideADistrict() {
        #expect(BundledDistrictLookup.district(at: at(40.5, -100.5), in: pair) == 1)
        #expect(BundledDistrictLookup.district(at: at(40.5, -99.85), in: pair) == 2)
    }

    @Test func staysSilentNearABorderInAHoleAndOutside() {
        // About 1.7 km and 850 m either side of the shared border.
        #expect(BundledDistrictLookup.district(at: at(40.5, -100.02), in: pair) == nil)
        #expect(BundledDistrictLookup.district(at: at(40.5, -99.99), in: pair) == nil)
        #expect(BundledDistrictLookup.district(at: at(40.5, -99.5), in: pair) == nil)
        #expect(BundledDistrictLookup.district(at: at(45, -100.5), in: pair) == nil)
    }

    @Test func measuresMetersToTheBorder() {
        let distance = BundledDistrictLookup.distanceToBorder(from: at(40.5, -100.1), of: pair[0].rings)
        #expect(abs(distance - 8_465) < 30)
    }

    /// The same places on both Congresses' maps, one in a state that redrew.
    @Test(arguments: [
        (40.2338, -111.6585, "UT", 119, 3), (40.2338, -111.6585, "UT", 120, 3),
        (39.74, -104.99, "CO", 119, 1), (39.74, -104.99, "CO", 120, 1),
        (33.45, -112.07, "AZ", 119, 3), (35.96, -83.92, "TN", 120, 2),
        // California's 13th in the 119th Congress, its 22nd in the 120th.
        (36.504987, -120.338664, "CA", 119, 13), (36.504987, -120.338664, "CA", 120, 22),
    ])
    func matchesTheCensusBureau(latitude: Double, longitude: Double, state: String, congress: Int, district: Int) async {
        #expect(await BundledDistrictLookup.district(
            at: at(latitude, longitude), state: state, congress: congress) == district)
    }

    @Test func leavesUnknownCongressesAndMontanaToTheCensusBureau() async {
        let newest = CongressionalDistrictMap.newestCongress
        #expect(await BundledDistrictLookup.district(at: at(39.74, -104.99), state: "CO", congress: newest + 1) == nil)
        #expect(await BundledDistrictLookup.district(at: at(45.78, -108.5), state: "MT", congress: newest) == nil)
    }
}
