//
//  NorwayCountyBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

struct NorwayCountyBoundaryLoaderTests {

    /// Norway fills the Storting across 19 valgdistrikter — the electoral
    /// districts coinciding with the pre-2020 counties (fylker).
    @Test func loadsBundledCountyBoundaries() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        #expect(counties.count == 19)
    }

    @Test func everyCountyHasNonEmptyGeometry() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        for county in counties {
            #expect(!county.rings.isEmpty, "\(county.name) has no rings")
            #expect(!county.fillPolygons.isEmpty, "\(county.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(county.fillPolygons.count <= county.rings.count)
        }
    }

    @Test func knownCountyIsPresentWithPlausibleCoordinates() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        let oslo = counties.first { $0.id == "Os" }
        #expect(oslo != nil)
        #expect(oslo?.name == "Oslo")
        let centroid = oslo?.centroid
        // Sits inside Oslo.
        #expect(centroid.map { (59.8 ... 60.1).contains($0.latitude) } == true)
        #expect(centroid.map { (10.5 ... 11.0).contains($0.longitude) } == true)
    }

    /// `id` is the Storting's own two-letter district code (`fylke.id`); every
    /// canonical district code, each once. Sør-Trøndelag ("ST") and
    /// Nord-Trøndelag ("NT") stay separate districts despite the county merger.
    @Test func countyIDsAreTheCanonicalStortingDistrictCodes() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        let ids = Set(counties.map(\.id))
        #expect(ids.count == counties.count)
        #expect(ids == [
            "AA", "Ak", "Bu", "Fi", "He", "Ho", "MR", "NT", "No", "Op",
            "Os", "Ro", "SF", "ST", "Te", "Tr", "VA", "Ve", "Øs",
        ])
    }

    /// District names match the member feed's `fylke.navn` so a later map tap
    /// can join the two.
    @Test func countyNamesMatchTheMemberFeedDistrictNames() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        let byID = Dictionary(uniqueKeysWithValues: counties.map { ($0.id, $0.name) })
        #expect(byID["NT"] == "Nord-Trøndelag")
        #expect(byID["ST"] == "Sør-Trøndelag")
        #expect(byID["MR"] == "Møre og Romsdal")
        #expect(byID["SF"] == "Sogn og Fjordane")
        #expect(byID["Øs"] == "Østfold")
    }

    @Test func everyCentroidFallsWithinNorway() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        for county in counties {
            let c = county.centroid
            #expect((57.9 ... 71.2).contains(c.latitude), "\(county.name) centroid latitude \(c.latitude)")
            #expect((4.5 ... 31.2).contains(c.longitude), "\(county.name) centroid longitude \(c.longitude)")
        }
    }

    @Test func finnmarkContainsKautokeino() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        let finnmark = counties.first { $0.id == "Fi" }
        #expect(finnmark != nil)
        #expect(finnmark?.name == "Finnmark")
        // Kautokeino, deep in Finnmark's interior.
        #expect(finnmark?.contains(CLLocationCoordinate2D(latitude: 69.01, longitude: 23.04)) == true)
    }

    @Test func hedmarkContainsElverum() {
        let counties = NorwayCountyBoundaryLoader.loadCounties()
        let hedmark = counties.first { $0.id == "He" }
        #expect(hedmark != nil)
        #expect(hedmark?.name == "Hedmark")
        // Elverum, well inside Hedmark.
        #expect(hedmark?.contains(CLLocationCoordinate2D(latitude: 60.88, longitude: 11.56)) == true)
    }
}
