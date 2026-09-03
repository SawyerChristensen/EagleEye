//
//  UKConstituencyBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct UKConstituencyBoundaryLoaderTests {

    @Test func loadsBundledConstituencyBoundaries() {
        let constituencies = UKConstituencyBoundaryLoader.loadConstituencies()
        #expect(constituencies.count == 650)
    }

    @Test func everyConstituencyHasNonEmptyGeometry() {
        let constituencies = UKConstituencyBoundaryLoader.loadConstituencies()
        for constituency in constituencies {
            #expect(!constituency.rings.isEmpty, "\(constituency.name) has no rings")
            #expect(!constituency.fillPolygons.isEmpty, "\(constituency.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(constituency.fillPolygons.count <= constituency.rings.count)
        }
    }

    @Test func knownConstituencyIsPresentWithPlausibleCoordinates() {
        let constituencies = UKConstituencyBoundaryLoader.loadConstituencies()
        let aldershot = constituencies.first { $0.id == "E14001063" }
        #expect(aldershot != nil)
        #expect(aldershot?.name == "Aldershot")
        let centroid = aldershot?.centroid
        #expect(centroid.map { (49.8...60.9).contains($0.latitude) } == true)
        #expect(centroid.map { (-8.7...1.8).contains($0.longitude) } == true)
    }

    @Test func constituencyIDsAreUnique() {
        let constituencies = UKConstituencyBoundaryLoader.loadConstituencies()
        let ids = Set(constituencies.map(\.id))
        #expect(ids.count == constituencies.count)
    }
}
