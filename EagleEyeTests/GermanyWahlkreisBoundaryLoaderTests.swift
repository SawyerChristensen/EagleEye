//
//  GermanyWahlkreisBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct GermanyWahlkreisBoundaryLoaderTests {

    @Test func loadsBundledWahlkreisBoundaries() {
        let wahlkreise = GermanyWahlkreisBoundaryLoader.loadWahlkreise()
        #expect(wahlkreise.count == 299)
    }

    @Test func everyWahlkreisHasNonEmptyGeometry() {
        let wahlkreise = GermanyWahlkreisBoundaryLoader.loadWahlkreise()
        for wahlkreis in wahlkreise {
            #expect(!wahlkreis.rings.isEmpty, "\(wahlkreis.name) has no rings")
            #expect(!wahlkreis.fillPolygons.isEmpty, "\(wahlkreis.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(wahlkreis.fillPolygons.count <= wahlkreis.rings.count)
        }
    }

    @Test func knownWahlkreisIsPresentWithPlausibleCoordinates() {
        let wahlkreise = GermanyWahlkreisBoundaryLoader.loadWahlkreise()
        let pankow = wahlkreise.first { $0.id == "75" }
        #expect(pankow != nil)
        #expect(pankow?.name == "Berlin-Pankow")
        let centroid = pankow?.centroid
        // Sits inside Berlin.
        #expect(centroid.map { (52.3 ... 52.8).contains($0.latitude) } == true)
        #expect(centroid.map { (13.1 ... 13.8).contains($0.longitude) } == true)
    }

    @Test func everyCentroidFallsWithinGermany() {
        let wahlkreise = GermanyWahlkreisBoundaryLoader.loadWahlkreise()
        for wahlkreis in wahlkreise {
            let c = wahlkreis.centroid
            #expect((47.0 ... 55.2).contains(c.latitude), "\(wahlkreis.name) centroid latitude \(c.latitude)")
            #expect((5.7 ... 15.2).contains(c.longitude), "\(wahlkreis.name) centroid longitude \(c.longitude)")
        }
    }

    @Test func wahlkreisIDsAreUniqueAndCoverOneToTwoNinetyNine() {
        let wahlkreise = GermanyWahlkreisBoundaryLoader.loadWahlkreise()
        let ids = Set(wahlkreise.map(\.id))
        #expect(ids.count == wahlkreise.count)
        #expect(ids == Set((1...299).map(String.init)))
    }
}
