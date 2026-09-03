//
//  BrazilStateBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
@testable import Politica

struct BrazilStateBoundaryLoaderTests {

    /// The 26 states plus the Distrito Federal.
    @Test func loadsBundledFederalUnitBoundaries() {
        let states = BrazilStateBoundaryLoader.loadStates()
        #expect(states.count == 27)
    }

    @Test func everyFederalUnitHasNonEmptyGeometry() {
        let states = BrazilStateBoundaryLoader.loadStates()
        for state in states {
            #expect(!state.rings.isEmpty, "\(state.name) has no rings")
            #expect(!state.fillPolygons.isEmpty, "\(state.name) has no drawable polygons")
            // A ring that simplifies below 3 points is dropped from `fillPolygons`,
            // so there is one polygon per ring at most, not exactly.
            #expect(state.fillPolygons.count <= state.rings.count)
        }
    }

    @Test func knownFederalUnitIsPresentWithPlausibleCoordinates() {
        let states = BrazilStateBoundaryLoader.loadStates()
        let saoPaulo = states.first { $0.id == "SP" }
        #expect(saoPaulo != nil)
        #expect(saoPaulo?.name == "São Paulo")
        let centroid = saoPaulo?.centroid
        // Sits inside the state of São Paulo.
        #expect(centroid.map { (-23.5 ... -21.0).contains($0.latitude) } == true)
        #expect(centroid.map { (-50.5 ... -47.0).contains($0.longitude) } == true)
    }

    @Test func everyCentroidFallsWithinBrazil() {
        let states = BrazilStateBoundaryLoader.loadStates()
        for state in states {
            let c = state.centroid
            #expect((-34.0 ... 6.0).contains(c.latitude), "\(state.name) centroid latitude \(c.latitude)")
            #expect((-74.0 ... -34.0).contains(c.longitude), "\(state.name) centroid longitude \(c.longitude)")
        }
    }

    /// `id` is the two-letter UF sigla `BrazilCongressService.members(forUF:)`
    /// filters on — every canonical sigla, each appearing once.
    @Test func federalUnitIDsAreTheCanonicalUFSiglas() {
        let states = BrazilStateBoundaryLoader.loadStates()
        let ids = Set(states.map(\.id))
        #expect(ids.count == states.count)
        #expect(ids == [
            "AC", "AL", "AP", "AM", "BA", "CE", "DF", "ES", "GO", "MA",
            "MT", "MS", "MG", "PA", "PB", "PR", "PE", "PI", "RJ", "RN",
            "RS", "RO", "RR", "SC", "SP", "SE", "TO",
        ])
    }

    @Test func distritoFederalContainsBrasilia() {
        let states = BrazilStateBoundaryLoader.loadStates()
        let df = states.first { $0.id == "DF" }
        #expect(df != nil)
        // Brasília's city center.
        #expect(df?.contains(.init(latitude: -15.79, longitude: -47.88)) == true)
    }
}
