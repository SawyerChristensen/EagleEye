//
//  OverlayBatcherTests.swift
//  EagleEyeTests
//

import Testing
import MapKit
@testable import Politica

/// Coverage for `OverlayBatcher`, which packs the map's state tints into a
/// few overlays: a batch holds one key's polygons, stays under `maxPoints`,
/// keeps each add's polygons together, and leaves a boundary added alone
/// alone.
struct OverlayBatcherTests {

    /// A square `size` degrees across with its lower-left corner at
    /// (`lon`, `lat`), traced with `points` points.
    private static func square(lon: Double, lat: Double, size: Double = 1, points: Int = 4) -> MKPolygon {
        let perSide = max(1, points / 4)
        var coordinates: [CLLocationCoordinate2D] = []
        let corners = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0), (0.0, 0.0)]
        for side in 0..<4 {
            let (x0, y0) = corners[side], (x1, y1) = corners[side + 1]
            for step in 0..<perSide {
                let t = Double(step) / Double(perSide)
                coordinates.append(CLLocationCoordinate2D(
                    latitude: lat + (y0 + (y1 - y0) * t) * size,
                    longitude: lon + (x0 + (x1 - x0) * t) * size))
            }
        }
        return MKPolygon(coordinates: coordinates, count: coordinates.count)
    }

    private static func polygonCounts(_ batcher: OverlayBatcher<String>) -> [Int] {
        batcher.overlays().map { $0.overlay.polygons.count }
    }

    private static func pointCounts(_ batcher: OverlayBatcher<String>) -> [Int] {
        batcher.overlays().map { $0.overlay.polygons.reduce(0) { $0 + $1.pointCount } }
    }

    @Test func polygonsUnderOneKeyShareABatch() {
        var batcher = OverlayBatcher<String>()
        batcher.add([Self.square(lon: -100, lat: 40)], to: "R")
        batcher.add([Self.square(lon: -99, lat: 40)], to: "R")
        #expect(Self.polygonCounts(batcher) == [2])
    }

    @Test func differentKeysNeverShareABatch() {
        var batcher = OverlayBatcher<String>()
        batcher.add([Self.square(lon: -100, lat: 40)], to: "R")
        batcher.add([Self.square(lon: -80, lat: 40)], to: "D")
        batcher.add([Self.square(lon: -95, lat: 40)], to: "R")
        let overlays = batcher.overlays()
        #expect(overlays.map { $0.key } == ["R", "D"])
        #expect(Self.polygonCounts(batcher) == [2, 1])
    }

    @Test func aBatchStaysUnderTheCap() {
        let cap = OverlayBatcher<String>.maxPoints
        var batcher = OverlayBatcher<String>()
        for index in 0..<3 {
            batcher.add([Self.square(lon: -120 + Double(index) * 5, lat: 40, points: cap / 2 - 100)], to: "R")
        }
        let counts = Self.pointCounts(batcher)
        #expect(counts == [cap - 200, cap / 2 - 100])
    }

    @Test func anAddBiggerThanTheCapGetsABatchOfItsOwn() {
        let cap = OverlayBatcher<String>.maxPoints
        var batcher = OverlayBatcher<String>()
        batcher.add([Self.square(lon: -150, lat: 60, points: cap * 2)], to: "R")
        batcher.add([Self.square(lon: -140, lat: 60)], to: "R")
        #expect(Self.pointCounts(batcher) == [cap * 2, 4])
    }

    @Test func anAddMadeAloneStaysAlone() {
        var batcher = OverlayBatcher<String>()
        batcher.add([Self.square(lon: -100, lat: 40)], to: "R", alone: true)
        batcher.add([Self.square(lon: -95, lat: 40)], to: "R")
        batcher.add([Self.square(lon: -90, lat: 40)], to: "R")
        #expect(Self.polygonCounts(batcher) == [1, 2])
    }

    @Test func oneAddsPolygonsStayTogether() {
        // A boundary's rings (mainland, islands, holes) are one add, and
        // never split across batches.
        let cap = OverlayBatcher<String>.maxPoints
        var batcher = OverlayBatcher<String>()
        batcher.add([Self.square(lon: -100, lat: 40, points: cap - 4)], to: "R")
        batcher.add([Self.square(lon: -90, lat: 40), Self.square(lon: -85, lat: 40)], to: "R")
        #expect(Self.polygonCounts(batcher) == [1, 2])
    }

    @Test func emptyAddsAreIgnored() {
        var batcher = OverlayBatcher<String>()
        batcher.add([], to: "R")
        batcher.add([], to: "R", alone: true)
        #expect(batcher.overlays().isEmpty)
    }

    @Test func theBundledStatesFitInAHandfulOfTints() {
        // Every state under one key: the cap alone splits them.
        let states = BoundaryLoader.loadStates()
        var batcher = OverlayBatcher<String>()
        for state in states {
            batcher.add(state.fillPolygons, to: "all")
        }
        let counts = Self.pointCounts(batcher)
        #expect(counts.reduce(0, +) == states.reduce(0) { $0 + $1.fillPolygons.reduce(0) { $0 + $1.pointCount } })
        #expect(counts.count < 10)
        #expect(counts.allSatisfy { $0 <= OverlayBatcher<String>.maxPoints })
    }
}
