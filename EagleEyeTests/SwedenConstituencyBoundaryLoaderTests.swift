//
//  SwedenConstituencyBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

struct SwedenConstituencyBoundaryLoaderTests {

    /// Sweden has 21 counties (län) — the electoral regions the 29 valkretsar
    /// are grouped on.
    @Test func loadsBundledConstituencyBoundaries() {
        let counties = SwedenConstituencyBoundaryLoader.loadConstituencies()
        #expect(counties.count == 21)
    }

    @Test func everyCountyHasNonEmptyGeometry() {
        let counties = SwedenConstituencyBoundaryLoader.loadConstituencies()
        for county in counties {
            #expect(!county.rings.isEmpty, "\(county.name) has no rings")
            #expect(!county.fillPolygons.isEmpty, "\(county.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(county.fillPolygons.count <= county.rings.count)
        }
    }

    @Test func knownCountyIsPresentWithPlausibleCoordinates() {
        let counties = SwedenConstituencyBoundaryLoader.loadConstituencies()
        let stockholm = counties.first { $0.id == "01" }
        #expect(stockholm != nil)
        #expect(stockholm?.name == "Stockholms län")
        let centroid = stockholm?.centroid
        // Sits inside Stockholm county.
        #expect(centroid.map { (58.8 ... 60.0).contains($0.latitude) } == true)
        #expect(centroid.map { (17.3 ... 19.1).contains($0.longitude) } == true)
    }

    @Test func everyCentroidFallsWithinSweden() {
        let counties = SwedenConstituencyBoundaryLoader.loadConstituencies()
        for county in counties {
            let c = county.centroid
            #expect((55.0 ... 69.3).contains(c.latitude), "\(county.name) centroid latitude \(c.latitude)")
            #expect((10.5 ... 24.5).contains(c.longitude), "\(county.name) centroid longitude \(c.longitude)")
        }
    }

    /// `id` is the two-digit SCB län code; every canonical county code, each
    /// once (11 / 15 / 16 are vacant after historical mergers).
    @Test func countyIDsAreTheCanonicalSCBLanCodes() {
        let counties = SwedenConstituencyBoundaryLoader.loadConstituencies()
        let ids = Set(counties.map(\.id))
        #expect(ids.count == counties.count)
        #expect(ids == [
            "01", "03", "04", "05", "06", "07", "08", "09", "10", "12", "13",
            "14", "17", "18", "19", "20", "21", "22", "23", "24", "25",
        ])
    }

    @Test func norrbottenContainsKiruna() {
        let counties = SwedenConstituencyBoundaryLoader.loadConstituencies()
        let norrbotten = counties.first { $0.id == "25" }
        #expect(norrbotten != nil)
        #expect(norrbotten?.name == "Norrbottens län")
        // Kiruna, deep in Norrbotten's interior.
        #expect(norrbotten?.contains(CLLocationCoordinate2D(latitude: 67.85, longitude: 20.22)) == true)
    }
}
