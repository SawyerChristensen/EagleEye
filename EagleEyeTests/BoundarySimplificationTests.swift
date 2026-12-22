//
//  BoundarySimplificationTests.swift
//  EagleEyeTests
//

import Testing
import CoreLocation
@testable import Politica

/// Coverage for `BoundaryLoader.simplifyWithoutCrossing` and the
/// self-crossing test behind it. MapKit draws an overlay holding a ring that
/// crosses itself on the CPU, tile by tile, so the loader must not create
/// such rings by simplifying, and must flag the few the Census files have
/// at full detail so the map can keep them in overlays of their own.
struct BoundarySimplificationTests {

    private static func ring(_ points: [(lon: Double, lat: Double)]) -> [CLLocationCoordinate2D] {
        points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
    }

    @Test func aSquareDoesNotCrossItself() {
        let square = Self.ring([(0, 0), (1, 0), (1, 1), (0, 1)])
        #expect(!BoundaryLoader.ringCrossesItself(square))
    }

    @Test func aClosedSquareDoesNotCrossItself() {
        // Closed the GeoJSON way, with the first point repeated at the end.
        let square = Self.ring([(0, 0), (1, 0), (1, 1), (0, 1), (0, 0)])
        #expect(!BoundaryLoader.ringCrossesItself(square))
    }

    @Test func aBowtieCrossesItself() {
        let bowtie = Self.ring([(0, 0), (1, 1), (1, 0), (0, 1)])
        #expect(BoundaryLoader.ringCrossesItself(bowtie))
    }

    @Test func aConcaveRingDoesNotCrossItself() {
        // A "U": deep notch, no crossing.
        let u = Self.ring([(0, 0), (3, 0), (3, 3), (2, 3), (2, 1), (1, 1), (1, 3), (0, 3)])
        #expect(!BoundaryLoader.ringCrossesItself(u))
    }

    @Test func aFoldDeepInALongRingIsFound() {
        // A long ring whose far end folds back across its start.
        var points: [(lon: Double, lat: Double)] = (0...200).map { (Double($0) * 0.01, 0) }
        points += [(2, 1), (0.505, 1), (0.505, -1)]
        #expect(BoundaryLoader.ringCrossesItself(Self.ring(points)))
    }

    @Test func tooShortToCross() {
        #expect(!BoundaryLoader.ringCrossesItself(Self.ring([(0, 0), (1, 1), (1, 0)])))
        #expect(!BoundaryLoader.ringCrossesItself([]))
    }

    @Test func aSimpleRingIsSimplifiedAsUsual() {
        // A dense circle: simplifying keeps it simple, so the normal
        // tolerance applies.
        let circle = (0..<2_000).map { step -> CLLocationCoordinate2D in
            let angle = Double(step) / 2_000 * 2 * .pi
            return CLLocationCoordinate2D(latitude: cos(angle), longitude: sin(angle))
        }
        let result = BoundaryLoader.simplifyWithoutCrossing(circle)
        #expect(result.isSimple)
        #expect(result.ring.count < circle.count)
        #expect(result.ring.count == BoundaryLoader.simplify(circle, tolerance: 0.001).count)
    }

    @Test func aRingThatCrossesAtFullDetailIsMarkedNotSimple() {
        let bowtie = Self.ring([(0, 0), (1, 1), (1, 0), (0, 1)])
        #expect(!BoundaryLoader.simplifyWithoutCrossing(bowtie).isSimple)
    }

    /// Districts whose bundled rings cross themselves even at full detail.
    private static let crossingAtFullDetail: Set<String> = ["0619", "0624", "2205"]

    @Test(arguments: CongressionalDistrictBoundaryLoaderTests.congresses)
    func loadedDistrictsDoNotCrossThemselves(congress: Int) {
        let districts = BoundaryLoader.loadDistricts(congress: congress)
        #expect(!districts.isEmpty)
        for district in districts where district.isSimple {
            let crosses = district.rings.contains { BoundaryLoader.ringCrossesItself($0) }
            #expect(!crosses, "\(district.id)")
        }
        let notSimple = Set(districts.filter { !$0.isSimple }.map(\.id))
        #expect(notSimple.isSubset(of: Self.crossingAtFullDetail))
    }

    @Test func loadedStatesDoNotCrossThemselves() {
        let states = BoundaryLoader.loadStates()
        #expect(!states.isEmpty)
        #expect(states.allSatisfy { $0.isSimple })
        for state in states {
            let crosses = state.rings.contains { BoundaryLoader.ringCrossesItself($0) }
            #expect(!crosses, "\(state.id)")
        }
    }
}
