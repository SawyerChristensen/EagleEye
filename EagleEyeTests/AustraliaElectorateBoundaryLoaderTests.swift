//
//  AustraliaElectorateBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct AustraliaElectorateBoundaryLoaderTests {

    @Test func loadsBundledElectorateBoundaries() {
        let electorates = AustraliaElectorateBoundaryLoader.loadElectorates()
        #expect(electorates.count == 150)
    }

    @Test func everyElectorateHasNonEmptyGeometry() {
        let electorates = AustraliaElectorateBoundaryLoader.loadElectorates()
        for electorate in electorates {
            #expect(!electorate.rings.isEmpty, "\(electorate.name) has no rings")
            #expect(!electorate.fillPolygons.isEmpty, "\(electorate.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(electorate.fillPolygons.count <= electorate.rings.count)
        }
    }

    @Test func knownElectorateIsPresentWithPlausibleCoordinates() {
        let electorates = AustraliaElectorateBoundaryLoader.loadElectorates()
        let sydney = electorates.first { $0.id == "sydney" }
        #expect(sydney != nil)
        #expect(sydney?.name == "Sydney")
        let centroid = sydney?.centroid
        // Sits inside the greater Sydney basin.
        #expect(centroid.map { (-34.2 ... -33.6).contains($0.latitude) } == true)
        #expect(centroid.map { (150.8 ... 151.4).contains($0.longitude) } == true)
    }

    @Test func everyCentroidFallsWithinAustralia() {
        let electorates = AustraliaElectorateBoundaryLoader.loadElectorates()
        for electorate in electorates {
            let c = electorate.centroid
            #expect((-44.0 ... -9.0).contains(c.latitude), "\(electorate.name) centroid latitude \(c.latitude)")
            #expect((96.0 ... 169.0).contains(c.longitude), "\(electorate.name) centroid longitude \(c.longitude)")
        }
    }

    @Test func electorateIDsAreUnique() {
        let electorates = AustraliaElectorateBoundaryLoader.loadElectorates()
        let ids = Set(electorates.map(\.id))
        #expect(ids.count == electorates.count)
    }

    @Test func canonicalNameCasingIsPreserved() {
        let electorates = AustraliaElectorateBoundaryLoader.loadElectorates()
        let names = Set(electorates.map(\.name))
        // Names the AEC source stores in inconsistent case; the bundle should
        // carry the canonical forms.
        #expect(names.contains("McEwen"))
        #expect(names.contains("O'Connor"))
        #expect(names.contains("Eden-Monaro"))
        #expect(names.contains("Kingsford Smith"))
    }
}
