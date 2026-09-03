//
//  NetherlandsProvinceBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

struct NetherlandsProvinceBoundaryLoaderTests {

    /// The Netherlands has exactly 12 provinces.
    @Test func loadsBundledProvinceBoundaries() {
        let provinces = NetherlandsProvinceBoundaryLoader.loadProvinces()
        #expect(provinces.count == 12)
    }

    @Test func everyProvinceHasNonEmptyGeometry() {
        let provinces = NetherlandsProvinceBoundaryLoader.loadProvinces()
        for province in provinces {
            #expect(!province.rings.isEmpty, "\(province.name) has no rings")
            #expect(!province.fillPolygons.isEmpty, "\(province.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(province.fillPolygons.count <= province.rings.count)
        }
    }

    @Test func knownProvinceIsPresentWithPlausibleCoordinates() {
        let provinces = NetherlandsProvinceBoundaryLoader.loadProvinces()
        let utrecht = provinces.first { $0.id == "PV26" }
        #expect(utrecht != nil)
        #expect(utrecht?.name == "Utrecht")
        let centroid = utrecht?.centroid
        // Sits inside the province of Utrecht.
        #expect(centroid.map { (51.9 ... 52.3).contains($0.latitude) } == true)
        #expect(centroid.map { (4.8 ... 5.5).contains($0.longitude) } == true)
    }

    @Test func everyCentroidFallsWithinTheNetherlands() {
        let provinces = NetherlandsProvinceBoundaryLoader.loadProvinces()
        for province in provinces {
            let c = province.centroid
            #expect((50.7 ... 53.6).contains(c.latitude), "\(province.name) centroid latitude \(c.latitude)")
            #expect((3.3 ... 7.3).contains(c.longitude), "\(province.name) centroid longitude \(c.longitude)")
        }
    }

    /// `id` is the CBS `statcode`; every canonical province code, each once.
    @Test func provinceIDsAreTheCanonicalCBSStatcodes() {
        let provinces = NetherlandsProvinceBoundaryLoader.loadProvinces()
        let ids = Set(provinces.map(\.id))
        #expect(ids.count == provinces.count)
        #expect(ids == [
            "PV20", "PV21", "PV22", "PV23", "PV24", "PV25",
            "PV26", "PV27", "PV28", "PV29", "PV30", "PV31",
        ])
    }

    @Test func zuidHollandContainsTheHague() {
        let provinces = NetherlandsProvinceBoundaryLoader.loadProvinces()
        let zuidHolland = provinces.first { $0.id == "PV28" }
        #expect(zuidHolland != nil)
        #expect(zuidHolland?.name == "Zuid-Holland")
        // The Hague (Den Haag), seat of the Tweede Kamer.
        #expect(zuidHolland?.contains(CLLocationCoordinate2D(latitude: 52.08, longitude: 4.31)) == true)
    }
}
