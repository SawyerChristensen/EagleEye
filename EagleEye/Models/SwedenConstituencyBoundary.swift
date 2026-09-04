//
//  SwedenConstituencyBoundary.swift
//  EagleEye
//
//  Swedish electoral-region border geometry, bundled as the 21 counties (län) —
//  the units the Riksdag's 29 multi-member constituencies (valkretsar) are
//  grouped on. Converted from the widely-used okfse/sweden-geojson repackaging
//  of SCB's published county geometry (WGS84 lon/lat). The Riksdag's 349 seats
//  are filled by party-list proportional representation across those 29
//  valkretsar — there are no single-member districts — so this layer is drawn
//  purely as a context overlay, and a tap surfaces a note that members are
//  elected by multi-member PR rather than any sitting member (see
//  `docs/InternationalExpansion.md`). Converted to the same compact
//  `{id, name, rings}` shape `WorldBoundaries.json` /
//  `NetherlandsProvinceBoundaries.json` / `BrazilStateBoundaries.json` use
//  (holes dropped, multi-polygons flattened into multiple rings, coordinates
//  rounded to 5 dp so the bundle stays ~24 KB). Mirrors
//  `NetherlandsProvinceBoundary` / `NetherlandsProvinceBoundaryLoader`'s
//  bundle → simplify → disk-cache pipeline and reuses `BoundaryLoader.simplify`
//  rather than duplicating that algorithm. Kept separate from the other
//  `SubdivisionBoundary` conformers since a Swedish county isn't a country, a
//  Westminster constituency, a Canadian riding, a Dáil constituency, a
//  Commonwealth electoral division, a Bundestagswahlkreis, a Brazilian federal
//  unit, or a Dutch province. `id` is the two-digit SCB län code ("01"…"25",
//  with 11/15/16 vacant after historical mergers), which is unique and stable;
//  `name` is the Swedish county name (e.g. "Stockholms län", "Skåne län"). The
//  regions aren't drawn on the map yet — the rendering side is a follow-up.
//

import Foundation
import CoreLocation
import MapKit

/// A single Swedish electoral region's (county / län) border geometry, ready to
/// draw on a map once the rendering side of the Sweden expansion is wired up.
struct SwedenConstituencyBoundary: SubdivisionBoundary {
    /// The two-digit SCB län code ("01"…"25"), which is unique and stable.
    let id: String
    /// County name (Swedish — e.g. "Stockholms län", "Västra Götalands län").
    let name: String
    /// Full-detail geometry (simplified to ~110m at load), mirroring
    /// `NetherlandsProvinceBoundary.rings`.
    let rings: [[CLLocationCoordinate2D]]
    /// A coarser copy (simplified to ~2km) for drawing once zoomed out,
    /// mirroring `NetherlandsProvinceBoundary.coarseRings`.
    let coarseRings: [[CLLocationCoordinate2D]]
    /// One full-detail `MKPolygon` per ring, ready to hand to MapKit.
    let fillPolygons: [MKPolygon]
    /// This boundary's bounding box in Mercator map-point space.
    let boundingBox: MKMapRect

    private static let coarseTolerance = 0.02

    init(id: String, name: String, rings: [[CLLocationCoordinate2D]]) {
        self.id = id
        self.name = name
        self.rings = rings
        self.coarseRings = rings.map { BoundaryLoader.simplify($0, tolerance: Self.coarseTolerance) }
        let polygons = rings.compactMap { ring -> MKPolygon? in
            guard ring.count > 2 else { return nil }
            return MKPolygon(coordinates: ring, count: ring.count)
        }
        self.fillPolygons = polygons
        var rect = MKMapRect.null
        for polygon in polygons {
            rect = rect.union(polygon.boundingMapRect)
        }
        self.boundingBox = rect
    }

    /// A point near the geometric middle of this county, used to pin its tap
    /// annotation on the map. Uses the largest ring by area — rather than
    /// averaging every ring — so a county with small detached islands still
    /// centers on its mainland. Mirrors `NetherlandsProvinceBoundary.centroid`.
    var centroid: CLLocationCoordinate2D {
        guard let largestRing = rings.max(by: { abs(Self.signedArea($0)) < abs(Self.signedArea($1)) }) else {
            return CLLocationCoordinate2D(latitude: 0, longitude: 0)
        }
        return Self.centroid(of: largestRing)
    }

    /// Whether `point` falls inside any of this boundary's rings, via
    /// ray-casting. Mirrors `NetherlandsProvinceBoundary.contains(_:)`.
    func contains(_ point: CLLocationCoordinate2D) -> Bool {
        rings.contains { Self.ringContains(point, $0) }
    }

    private static func ringContains(_ point: CLLocationCoordinate2D, _ ring: [CLLocationCoordinate2D]) -> Bool {
        var inside = false
        var j = ring.count - 1
        for i in 0..<ring.count {
            let pi = ring[i]
            let pj = ring[j]
            if (pi.latitude > point.latitude) != (pj.latitude > point.latitude) {
                let slope = (pj.longitude - pi.longitude) / (pj.latitude - pi.latitude)
                let intersectLongitude = pi.longitude + slope * (point.latitude - pi.latitude)
                if point.longitude < intersectLongitude {
                    inside.toggle()
                }
            }
            j = i
        }
        return inside
    }

    /// Signed area of a ring via the shoelace formula (positive/negative
    /// indicates winding order; magnitude is what matters for ring size).
    private static func signedArea(_ ring: [CLLocationCoordinate2D]) -> Double {
        guard ring.count > 2 else { return 0 }
        var sum = 0.0
        for i in 0..<ring.count {
            let p0 = ring[i]
            let p1 = ring[(i + 1) % ring.count]
            sum += p0.longitude * p1.latitude - p1.longitude * p0.latitude
        }
        return sum / 2
    }

    /// Area-weighted centroid of a polygon ring, which lands inside the shape
    /// far more reliably than a plain average of its vertices.
    private static func centroid(of ring: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D {
        let area = signedArea(ring)
        guard ring.count > 2, abs(area) > .ulpOfOne else {
            let lat = ring.map(\.latitude).reduce(0, +) / Double(max(ring.count, 1))
            let lon = ring.map(\.longitude).reduce(0, +) / Double(max(ring.count, 1))
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        var cx = 0.0
        var cy = 0.0
        for i in 0..<ring.count {
            let p0 = ring[i]
            let p1 = ring[(i + 1) % ring.count]
            let cross = p0.longitude * p1.latitude - p1.longitude * p0.latitude
            cx += (p0.longitude + p1.longitude) * cross
            cy += (p0.latitude + p1.latitude) * cross
        }
        cx /= (6 * area)
        cy /= (6 * area)
        return CLLocationCoordinate2D(latitude: cy, longitude: cx)
    }
}

private struct SwedenConstituencyFeatureDTO: Codable {
    let id: String
    let name: String
    let rings: [[[Double]]]
}

private struct SwedenConstituencyCollectionDTO: Codable {
    let features: [SwedenConstituencyFeatureDTO]
}

/// Loads bundled Swedish county boundary geometry. Mirrors
/// `NetherlandsProvinceBoundaryLoader`'s bundle-parse → Douglas-Peucker-simplify
/// → disk-cache pipeline, reusing `BoundaryLoader.simplify(_:tolerance:)` rather
/// than duplicating that algorithm.
enum SwedenConstituencyBoundaryLoader {
    private static let simplificationTolerance = 0.001 // degrees, ≈110m

    static func loadConstituencies() -> [SwedenConstituencyBoundary] {
        load()
    }

    /// Bumped when the on-load simplification changes, so a stale cache from
    /// an older build is ignored rather than decoded into the wrong geometry.
    private static let cacheVersion = 1

    /// Same as `loadConstituencies()`, but decodes the persisted thinned
    /// geometry when available so later launches skip the expensive bundle parse.
    static func loadConstituenciesCached() -> [SwedenConstituencyBoundary] {
        if let url = cacheURL(),
           let data = try? Data(contentsOf: url),
           let collection = try? JSONDecoder().decode(SwedenConstituencyCollectionDTO.self, from: data) {
            return collection.features.map(makeBoundary)
        }
        let boundaries = load()
        persist(boundaries)
        return boundaries
    }

    private static func makeBoundary(from feature: SwedenConstituencyFeatureDTO) -> SwedenConstituencyBoundary {
        SwedenConstituencyBoundary(
            id: feature.id,
            name: feature.name,
            rings: feature.rings.map { ring in
                ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
            }
        )
    }

    private static func cacheURL() -> URL? {
        guard let dir = try? FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ) else { return nil }
        return dir.appendingPathComponent("SwedenConstituencyBoundaries-simplified-v\(cacheVersion).json")
    }

    /// Writes the already-simplified rings back out in the same `[lng, lat]`
    /// shape the bundle uses, so `loadConstituenciesCached` can round-trip them.
    private static func persist(_ boundaries: [SwedenConstituencyBoundary]) {
        guard !boundaries.isEmpty, let url = cacheURL() else { return }
        let collection = SwedenConstituencyCollectionDTO(features: boundaries.map { boundary in
            SwedenConstituencyFeatureDTO(
                id: boundary.id,
                name: boundary.name,
                rings: boundary.rings.map { ring in ring.map { [$0.longitude, $0.latitude] } }
            )
        })
        if let data = try? JSONEncoder().encode(collection) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func load() -> [SwedenConstituencyBoundary] {
        guard let url = Bundle.main.url(forResource: "SwedenConstituencyBoundaries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let collection = try? JSONDecoder().decode(SwedenConstituencyCollectionDTO.self, from: data) else {
            return []
        }
        return collection.features.map { feature in
            SwedenConstituencyBoundary(
                id: feature.id,
                name: feature.name,
                rings: feature.rings.map { ring in
                    BoundaryLoader.simplify(
                        ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) },
                        tolerance: simplificationTolerance
                    )
                }
            )
        }
    }
}
