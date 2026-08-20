//
//  CountryBoundary.swift
//  EagleEye
//
//  World country border geometry, bundled from Natural Earth's public-domain
//  1:110m scale "Admin 0 – Countries" dataset (naturalearthdata.com), the
//  first data groundwork for the "other countries" map feature. Kept
//  separate from `MapBoundary`/`BoundaryLoader` (which mirror this file's
//  bundle → simplify → disk-cache pipeline) since a country isn't a US
//  state/district and shouldn't inherit their state-code/district-number
//  display helpers. Countries aren't drawn on the map yet — that, plus
//  disputed-territory rendering, is left to the map-rendering follow-up.
//

import Foundation
import CoreLocation
import MapKit

/// A single country's border geometry, ready to draw on a map once the
/// rendering side of the "other countries" feature is wired up.
struct CountryBoundary: Identifiable {
    /// ISO 3166-1 alpha-3 country code (e.g. "USA", "FRA").
    let id: String
    let name: String
    /// Full-detail geometry (simplified to ~110m at load), mirroring
    /// `MapBoundary.rings`.
    let rings: [[CLLocationCoordinate2D]]
    /// A coarser copy (simplified to ~2km) for drawing once zoomed out,
    /// mirroring `MapBoundary.coarseRings`.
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
}

private struct CountryFeatureDTO: Codable {
    let id: String
    let name: String
    let rings: [[[Double]]]
}

private struct CountryCollectionDTO: Codable {
    let features: [CountryFeatureDTO]
}

/// Loads bundled world-country boundary geometry. Mirrors `BoundaryLoader`'s
/// bundle-parse → Douglas-Peucker-simplify → disk-cache pipeline, reusing its
/// `simplify(_:tolerance:)` rather than duplicating that algorithm.
enum CountryBoundaryLoader {
    private static let simplificationTolerance = 0.001 // degrees, ≈110m

    static func loadCountries() -> [CountryBoundary] {
        load()
    }

    /// Bumped when the on-load simplification changes, so a stale cache from
    /// an older build is ignored rather than decoded into the wrong geometry.
    private static let cacheVersion = 1

    /// Same as `loadCountries()`, but decodes the persisted thinned geometry
    /// when available so later launches skip the expensive bundle parse.
    static func loadCountriesCached() -> [CountryBoundary] {
        if let url = cacheURL(),
           let data = try? Data(contentsOf: url),
           let collection = try? JSONDecoder().decode(CountryCollectionDTO.self, from: data) {
            return collection.features.map(makeBoundary)
        }
        let boundaries = load()
        persist(boundaries)
        return boundaries
    }

    private static func makeBoundary(from feature: CountryFeatureDTO) -> CountryBoundary {
        CountryBoundary(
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
        return dir.appendingPathComponent("WorldBoundaries-simplified-v\(cacheVersion).json")
    }

    /// Writes the already-simplified rings back out in the same `[lng, lat]`
    /// shape the bundle uses, so `loadCountriesCached` can round-trip them.
    private static func persist(_ boundaries: [CountryBoundary]) {
        guard !boundaries.isEmpty, let url = cacheURL() else { return }
        let collection = CountryCollectionDTO(features: boundaries.map { boundary in
            CountryFeatureDTO(
                id: boundary.id,
                name: boundary.name,
                rings: boundary.rings.map { ring in ring.map { [$0.longitude, $0.latitude] } }
            )
        })
        if let data = try? JSONEncoder().encode(collection) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func load() -> [CountryBoundary] {
        guard let url = Bundle.main.url(forResource: "WorldBoundaries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let collection = try? JSONDecoder().decode(CountryCollectionDTO.self, from: data) else {
            return []
        }
        return collection.features.map { feature in
            CountryBoundary(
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
