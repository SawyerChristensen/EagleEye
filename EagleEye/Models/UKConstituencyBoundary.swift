//
//  UKConstituencyBoundary.swift
//  EagleEye
//
//  Westminster parliamentary constituency border geometry, bundled from the
//  ONS Open Geography Portal's "Westminster Parliamentary Constituencies
//  (July 2024) Boundaries UK BUC" dataset (geoportal.statistics.gov.uk) —
//  the ultra-generalised (500m), coastline-clipped variant, converted to the
//  same compact `{id, name, rings}` shape `WorldBoundaries.json` uses (holes
//  dropped, multi-polygons flattened into multiple rings). This is the map
//  data groundwork for the UK expansion (see `docs/InternationalExpansion.md`);
//  it mirrors `CountryBoundary`/`CountryBoundaryLoader`'s bundle → simplify →
//  disk-cache pipeline and reuses `BoundaryLoader.simplify` rather than
//  duplicating that algorithm. Kept separate from `CountryBoundary` since a
//  constituency isn't a country and carries its own ONS `PCON24CD` code
//  instead of an ISO-3166 id. Constituencies aren't drawn on the map yet —
//  the rendering side is a follow-up.
//

import Foundation
import CoreLocation
import MapKit

/// A single Westminster constituency's border geometry, ready to draw on a
/// map once the rendering side of the UK expansion is wired up.
struct UKConstituencyBoundary: SubdivisionBoundary {
    /// ONS constituency code (`PCON24CD`, e.g. "E14001063").
    let id: String
    /// Constituency name (`PCON24NM`, e.g. "Aldershot").
    let name: String
    /// Full-detail geometry (simplified to ~110m at load), mirroring
    /// `CountryBoundary.rings`.
    let rings: [[CLLocationCoordinate2D]]
    /// A coarser copy (simplified to ~2km) for drawing once zoomed out,
    /// mirroring `CountryBoundary.coarseRings`.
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

    /// A point near the geometric middle of this constituency, used to pin its
    /// member annotation on the map. Uses the largest ring by area — rather
    /// than averaging every ring — so a constituency with small offshore
    /// islands still centers on its main body. Mirrors `CountryBoundary.centroid`.
    var centroid: CLLocationCoordinate2D {
        guard let largestRing = rings.max(by: { abs(Self.signedArea($0)) < abs(Self.signedArea($1)) }) else {
            return CLLocationCoordinate2D(latitude: 0, longitude: 0)
        }
        return Self.centroid(of: largestRing)
    }

    /// Whether `point` falls inside any of this boundary's rings, via
    /// ray-casting. Mirrors `CountryBoundary.contains(_:)`.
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

private struct UKConstituencyFeatureDTO: Codable {
    let id: String
    let name: String
    let rings: [[[Double]]]
}

private struct UKConstituencyCollectionDTO: Codable {
    let features: [UKConstituencyFeatureDTO]
}

/// Loads bundled Westminster constituency boundary geometry. Mirrors
/// `CountryBoundaryLoader`'s bundle-parse → Douglas-Peucker-simplify →
/// disk-cache pipeline, reusing `BoundaryLoader.simplify(_:tolerance:)`
/// rather than duplicating that algorithm.
enum UKConstituencyBoundaryLoader {
    private static let simplificationTolerance = 0.001 // degrees, ≈110m

    static func loadConstituencies() -> [UKConstituencyBoundary] {
        load()
    }

    /// Bumped when the on-load simplification changes, so a stale cache from
    /// an older build is ignored rather than decoded into the wrong geometry.
    private static let cacheVersion = 1

    /// Same as `loadConstituencies()`, but decodes the persisted thinned
    /// geometry when available so later launches skip the expensive bundle
    /// parse.
    static func loadConstituenciesCached() -> [UKConstituencyBoundary] {
        if let url = cacheURL(),
           let data = try? Data(contentsOf: url),
           let collection = try? JSONDecoder().decode(UKConstituencyCollectionDTO.self, from: data) {
            return collection.features.map(makeBoundary)
        }
        let boundaries = load()
        persist(boundaries)
        return boundaries
    }

    private static func makeBoundary(from feature: UKConstituencyFeatureDTO) -> UKConstituencyBoundary {
        UKConstituencyBoundary(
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
        return dir.appendingPathComponent("UKConstituencyBoundaries-simplified-v\(cacheVersion).json")
    }

    /// Writes the already-simplified rings back out in the same `[lng, lat]`
    /// shape the bundle uses, so `loadConstituenciesCached` can round-trip them.
    private static func persist(_ boundaries: [UKConstituencyBoundary]) {
        guard !boundaries.isEmpty, let url = cacheURL() else { return }
        let collection = UKConstituencyCollectionDTO(features: boundaries.map { boundary in
            UKConstituencyFeatureDTO(
                id: boundary.id,
                name: boundary.name,
                rings: boundary.rings.map { ring in ring.map { [$0.longitude, $0.latitude] } }
            )
        })
        if let data = try? JSONEncoder().encode(collection) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func load() -> [UKConstituencyBoundary] {
        guard let url = Bundle.main.url(forResource: "UKConstituencyBoundaries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let collection = try? JSONDecoder().decode(UKConstituencyCollectionDTO.self, from: data) else {
            return []
        }
        return collection.features.map { feature in
            UKConstituencyBoundary(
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
