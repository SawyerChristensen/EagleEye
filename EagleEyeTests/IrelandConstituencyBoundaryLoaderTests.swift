//
//  IrelandConstituencyBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct IrelandConstituencyBoundaryLoaderTests {

    @Test func loadsBundledConstituencyBoundaries() {
        let constituencies = IrelandConstituencyBoundaryLoader.loadConstituencies()
        #expect(constituencies.count == 43)
    }

    @Test func everyConstituencyHasNonEmptyGeometry() {
        let constituencies = IrelandConstituencyBoundaryLoader.loadConstituencies()
        for constituency in constituencies {
            #expect(!constituency.rings.isEmpty, "\(constituency.name) has no rings")
            #expect(!constituency.fillPolygons.isEmpty, "\(constituency.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(constituency.fillPolygons.count <= constituency.rings.count)
        }
    }

    @Test func knownConstituencyIsPresentWithPlausibleCoordinates() {
        let constituencies = IrelandConstituencyBoundaryLoader.loadConstituencies()
        let dublinCentral = constituencies.first { $0.id == "26000517" }
        #expect(dublinCentral != nil)
        #expect(dublinCentral?.name == "Dublin Central")
        let centroid = dublinCentral?.centroid
        #expect(centroid.map { (51.4...55.5).contains($0.latitude) } == true)
        #expect(centroid.map { (-10.6...(-5.9)).contains($0.longitude) } == true)
    }

    @Test func constituencyIDsAreUnique() {
        let constituencies = IrelandConstituencyBoundaryLoader.loadConstituencies()
        let ids = Set(constituencies.map(\.id))
        #expect(ids.count == constituencies.count)
    }
}
