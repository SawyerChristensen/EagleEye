//
//  FranceConstituencyBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct FranceConstituencyBoundaryLoaderTests {

    @Test func loadsBundledConstituencyBoundaries() {
        let constituencies = FranceConstituencyBoundaryLoader.loadConstituencies()
        #expect(constituencies.count == 559)
    }

    @Test func everyConstituencyHasNonEmptyGeometry() {
        let constituencies = FranceConstituencyBoundaryLoader.loadConstituencies()
        for constituency in constituencies {
            #expect(!constituency.rings.isEmpty, "\(constituency.name) has no rings")
            #expect(!constituency.fillPolygons.isEmpty, "\(constituency.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(constituency.fillPolygons.count <= constituency.rings.count)
        }
    }

    @Test func knownConstituencyIsPresentWithPlausibleCoordinates() {
        let constituencies = FranceConstituencyBoundaryLoader.loadConstituencies()
        let paris1 = constituencies.first { $0.id == "7501" }
        #expect(paris1 != nil)
        #expect(paris1?.name == "Paris – 1ère circonscription")
        let centroid = paris1?.centroid
        // Metropolitan France's rough bounding box; loose enough to tolerate
        // simplification drift while still catching a wildly wrong coordinate.
        #expect(centroid.map { (41.0...51.5).contains($0.latitude) } == true)
        #expect(centroid.map { (-5.5...9.7).contains($0.longitude) } == true)
    }

    @Test func constituencyIDsAreUnique() {
        let constituencies = FranceConstituencyBoundaryLoader.loadConstituencies()
        let ids = Set(constituencies.map(\.id))
        #expect(ids.count == constituencies.count)
    }

    @Test func overseasDepartmentIsPresent() {
        // Réunion's INSEE department code is "ZD"; confirms the bundle covers
        // overseas circonscriptions, not just metropolitan France.
        let constituencies = FranceConstituencyBoundaryLoader.loadConstituencies()
        #expect(constituencies.contains { $0.id.hasPrefix("ZD") })
    }
}
