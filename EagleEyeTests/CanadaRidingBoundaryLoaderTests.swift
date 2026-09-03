//
//  CanadaRidingBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct CanadaRidingBoundaryLoaderTests {

    @Test func loadsBundledRidingBoundaries() {
        let ridings = CanadaRidingBoundaryLoader.loadRidings()
        #expect(ridings.count == 343)
    }

    @Test func everyRidingHasNonEmptyGeometry() {
        let ridings = CanadaRidingBoundaryLoader.loadRidings()
        for riding in ridings {
            #expect(!riding.rings.isEmpty, "\(riding.name) has no rings")
            #expect(!riding.fillPolygons.isEmpty, "\(riding.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(riding.fillPolygons.count <= riding.rings.count)
        }
    }

    @Test func knownRidingIsPresentWithPlausibleCoordinates() {
        let ridings = CanadaRidingBoundaryLoader.loadRidings()
        let ottawaCentre = ridings.first { $0.id == "35079" }
        #expect(ottawaCentre != nil)
        #expect(ottawaCentre?.name == "Ottawa Centre")
        let centroid = ottawaCentre?.centroid
        #expect(centroid.map { (41.6...83.2).contains($0.latitude) } == true)
        #expect(centroid.map { (-141.1...(-52.5)).contains($0.longitude) } == true)
    }

    @Test func ridingIDsAreUnique() {
        let ridings = CanadaRidingBoundaryLoader.loadRidings()
        let ids = Set(ridings.map(\.id))
        #expect(ids.count == ridings.count)
    }
}
