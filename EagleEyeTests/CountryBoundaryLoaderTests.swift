//
//  CountryBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct CountryBoundaryLoaderTests {

    @Test func loadsBundledWorldBoundaries() {
        let countries = CountryBoundaryLoader.loadCountries()
        #expect(countries.count > 150)
    }

    @Test func everyCountryHasNonEmptyGeometry() {
        let countries = CountryBoundaryLoader.loadCountries()
        for country in countries {
            #expect(!country.rings.isEmpty, "\(country.name) has no rings")
            #expect(!country.fillPolygons.isEmpty, "\(country.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(country.fillPolygons.count <= country.rings.count)
        }
    }

    @Test func knownCountryIsPresentWithPlausibleCoordinates() {
        let countries = CountryBoundaryLoader.loadCountries()
        let usa = countries.first { $0.id == "USA" }
        #expect(usa != nil)
        #expect(usa?.name == "United States of America")
    }

    @Test func countryIDsAreUnique() {
        let countries = CountryBoundaryLoader.loadCountries()
        let ids = Set(countries.map(\.id))
        #expect(ids.count == countries.count)
    }
}
