//
//  NorwayCountyBoundary.swift
//  EagleEye
//
//  Norwegian electoral-district border geometry, bundled as the 19 valgdistrikter
//  the Storting's 169 seats are filled across. The districts coincide with the
//  pre-2020 counties (fylker) — Norway's Constitution (§ 57) still lists the 19
//  historical counties as the electoral districts even after the 2018/2020 county
//  mergers, so Sør-Trøndelag and Nord-Trøndelag remain separate districts here
//  although the county Trøndelag merged them. Converted from the widely-used
//  torgeir/norway.js repackaging of Kartverket's pre-2018 county geometry (WGS84
//  lon/lat). The Storting's seats are filled by party-list proportional
//  representation across those 19 multi-member districts — there are no
//  single-member seats — so this layer is drawn purely as a context overlay, and
//  a tap surfaces a note that members are elected by multi-member PR rather than
//  any sitting member (see `docs/InternationalExpansion.md`). Converted to the
//  same compact `{id, name, rings}` shape `WorldBoundaries.json` /
//  `SwedenConstituencyBoundaries.json` / `NetherlandsProvinceBoundaries.json`
//  use (holes dropped, multi-polygons flattened into a few large rings,
//  coordinates rounded to 5 dp). Mirrors
//  `SwedenConstituencyBoundary` / `SwedenConstituencyBoundaryLoader`'s
//  bundle → simplify → disk-cache pipeline and reuses `BoundaryLoader.simplify`
//  rather than duplicating that algorithm. Kept separate from the other
//  `SubdivisionBoundary` conformers since a Norwegian valgdistrikt isn't a
//  country, a Westminster constituency, a Canadian riding, a Dáil constituency, a
//  Commonwealth electoral division, a Bundestagswahlkreis, a Brazilian federal
//  unit, a Dutch province, or a Swedish county. `id` is the Storting's own
//  two-letter district code (`fylke.id` from `data.stortinget.no`: "Os", "Ho",
//  "NT", …), which is unique and stable; `name` is the Norwegian district name
//  matching the member feed's `fylke.navn` (e.g. "Oslo", "Nord-Trøndelag"). The
//  regions aren't drawn on the map yet — the rendering side is a follow-up.
//

import Foundation
import CoreLocation
import MapKit

/// A single Norwegian electoral district's (valgdistrikt / pre-2020 fylke)
/// border geometry, ready to draw on a map once the rendering side of the
/// Norway expansion is wired up.
struct NorwayCountyBoundary: SubdivisionBoundary {
    /// The Storting's two-letter district code (`fylke.id` — "Os", "Ho", "NT",
    /// …), which is unique and stable.
    let id: String
    /// District name (Norwegian — e.g. "Oslo", "Hordaland", "Nord-Trøndelag"),
    /// matching the member feed's `fylke.navn`.
    let name: String
    /// Full-detail geometry (simplified to ~110m at load), mirroring
    /// `SwedenConstituencyBoundary.rings`.
    let rings: [[CLLocationCoordinate2D]]
    /// A coarser copy (simplified to ~2km) for drawing once zoomed out,
    /// mirroring `SwedenConstituencyBoundary.coarseRings`.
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

    /// A point near the geometric middle of this district, used to pin its tap
    /// annotation on the map. Uses the largest ring by area — rather than
    /// averaging every ring — so a district with small detached islands still
    /// centers on its mainland. Mirrors `SwedenConstituencyBoundary.centroid`.
    var centroid: CLLocationCoordinate2D {
        guard let largestRing = rings.max(by: { abs(Self.signedArea($0)) < abs(Self.signedArea($1)) }) else {
            return CLLocationCoordinate2D(latitude: 0, longitude: 0)
        }
        return Self.centroid(of: largestRing)
    }

    /// Whether `point` falls inside any of this boundary's rings, via
    /// ray-casting. Mirrors `SwedenConstituencyBoundary.contains(_:)`.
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

private struct NorwayCountyFeatureDTO: Codable {
    let id: String
    let name: String
    let rings: [[[Double]]]
}

private struct NorwayCountyCollectionDTO: Codable {
    let features: [NorwayCountyFeatureDTO]
}

/// Loads bundled Norwegian electoral-district boundary geometry. Mirrors
/// `SwedenConstituencyBoundaryLoader`'s bundle-parse → Douglas-Peucker-simplify
/// → disk-cache pipeline, reusing `BoundaryLoader.simplify(_:tolerance:)` rather
/// than duplicating that algorithm.
enum NorwayCountyBoundaryLoader {
    private static let simplificationTolerance = 0.001 // degrees, ≈110m

    static func loadCounties() -> [NorwayCountyBoundary] {
        load()
    }

    /// Bumped when the on-load simplification changes, so a stale cache from
    /// an older build is ignored rather than decoded into the wrong geometry.
    private static let cacheVersion = 1

    /// Same as `loadCounties()`, but decodes the persisted thinned geometry when
    /// available so later launches skip the expensive bundle parse.
    static func loadCountiesCached() -> [NorwayCountyBoundary] {
        if let url = cacheURL(),
           let data = try? Data(contentsOf: url),
           let collection = try? JSONDecoder().decode(NorwayCountyCollectionDTO.self, from: data) {
            return collection.features.map(makeBoundary)
        }
        let boundaries = load()
        persist(boundaries)
        return boundaries
    }

    private static func makeBoundary(from feature: NorwayCountyFeatureDTO) -> NorwayCountyBoundary {
        NorwayCountyBoundary(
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
        return dir.appendingPathComponent("NorwayCountyBoundaries-simplified-v\(cacheVersion).json")
    }

    /// Writes the already-simplified rings back out in the same `[lng, lat]`
    /// shape the bundle uses, so `loadCountiesCached` can round-trip them.
    private static func persist(_ boundaries: [NorwayCountyBoundary]) {
        guard !boundaries.isEmpty, let url = cacheURL() else { return }
        let collection = NorwayCountyCollectionDTO(features: boundaries.map { boundary in
            NorwayCountyFeatureDTO(
                id: boundary.id,
                name: boundary.name,
                rings: boundary.rings.map { ring in ring.map { [$0.longitude, $0.latitude] } }
            )
        })
        if let data = try? JSONEncoder().encode(collection) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func load() -> [NorwayCountyBoundary] {
        guard let url = Bundle.main.url(forResource: "NorwayCountyBoundaries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let collection = try? JSONDecoder().decode(NorwayCountyCollectionDTO.self, from: data) else {
            return []
        }
        return collection.features.map { feature in
            NorwayCountyBoundary(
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
