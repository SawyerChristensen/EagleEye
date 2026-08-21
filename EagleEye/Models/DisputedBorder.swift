//
//  DisputedBorder.swift
//  EagleEye
//
//  Disputed border lines (Kashmir's Line of Control, Western Sahara, Crimea,
//  Golan Heights, etc.), bundled from Natural Earth's public-domain 1:50m
//  "Admin 0 – Boundary Lines (Disputed Areas)" dataset (naturalearthdata.com)
//  — the same source and license as `WorldBoundaries.json`/`CountryBoundary`.
//  Drawn as a dashed overlay layered on top of the base country outlines,
//  mirroring how Google Maps distinguishes contested borders from settled
//  ones, rather than baked into any one country's polygon.
//

import Foundation
import CoreLocation
import MapKit

/// A single disputed border line, ready to draw dashed on top of the base
/// country outlines.
struct DisputedBorder: Identifiable {
    /// Natural Earth's `BRK_A3` code where present, else a synthesized id —
    /// unique per line, not per disputed region (a region can be traced by
    /// more than one line segment).
    let id: String
    let name: String
    let points: [CLLocationCoordinate2D]
    let polyline: MKPolyline

    init(id: String, name: String, points: [CLLocationCoordinate2D]) {
        self.id = id
        self.name = name
        self.points = points
        self.polyline = MKPolyline(coordinates: points, count: points.count)
    }
}

private struct DisputedBorderFeatureDTO: Codable {
    let id: String
    let name: String
    let points: [[Double]]
}

private struct DisputedBorderCollectionDTO: Codable {
    let features: [DisputedBorderFeatureDTO]
}

/// Loads the bundled disputed-border geometry. The dataset is small (34
/// lines, a few hundred points total), so unlike `CountryBoundaryLoader`
/// there's no simplification or disk-caching pipeline — parsing the bundle
/// directly is already cheap enough to do on every launch.
enum DisputedBorderLoader {
    static func loadDisputedBorders() -> [DisputedBorder] {
        guard let url = Bundle.main.url(forResource: "DisputedBorders", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let collection = try? JSONDecoder().decode(DisputedBorderCollectionDTO.self, from: data) else {
            return []
        }
        return collection.features.map { feature in
            DisputedBorder(
                id: feature.id,
                name: feature.name,
                points: feature.points.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
            )
        }
    }
}
