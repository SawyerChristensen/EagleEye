//
//  OverlayBatcher.swift
//  EagleEye
//
//  Packs boundary polygons into a few `MKMultiPolygon` overlays for the
//  map. MapKit's cost per overlay is real: it builds and keeps GPU geometry
//  for each overlay in each map tile, and walks the whole overlay list on
//  the main thread as the camera moves.
//
//  Only for layers that are filled, not stroked. MapKit strokes an overlay
//  as one layer, so an edge two polygons of one batch share is stroked once,
//  where two overlays each stroke it: batched district or state outlines
//  come out lighter wherever neighbors meet. Profiled in December 2026,
//  batches that avoid that by never holding two neighbors spread across
//  whole states and cost MapKit more than one overlay per boundary did.
//
//  Batches can't grow without limit either: one overlay holding every
//  district of a party was too big for MapKit's GPU path and drew entirely
//  on the CPU, far slower than either. `maxPoints` keeps every batch well
//  under that.
//

import MapKit

/// Collects polygons under a batch key (for state tints, the governor's
/// party) and hands back overlays of at most `maxPoints` points each, in
/// the order the batches were started. Each add's polygons stay together.
struct OverlayBatcher<Key: Hashable> {
    /// The most points a batch takes before a new one is started. A single
    /// add bigger than this gets a batch of its own rather than being split.
    static var maxPoints: Int { 4_000 }

    private var batches: [(key: Key, polygons: [MKPolygon], points: Int)] = []
    /// The batch further adds under each key go into.
    private var openBatch: [Key: Int] = [:]

    /// Adds `polygons` under `key`. With `alone`, they get a batch no other
    /// add will join: for a boundary MapKit has to draw on the CPU (one that
    /// crosses itself), so it doesn't take others along. Empty lists are
    /// ignored.
    mutating func add(_ polygons: [MKPolygon], to key: Key, alone: Bool = false) {
        guard !polygons.isEmpty else { return }
        let points = polygons.reduce(0) { $0 + $1.pointCount }
        if !alone, let index = openBatch[key], batches[index].points + points <= Self.maxPoints {
            batches[index].polygons.append(contentsOf: polygons)
            batches[index].points += points
            return
        }
        batches.append((key, polygons, points))
        if !alone {
            openBatch[key] = batches.count - 1
        }
    }

    /// One overlay per batch, with the key it was made under.
    func overlays() -> [(key: Key, overlay: MKMultiPolygon)] {
        batches.map { ($0.key, MKMultiPolygon($0.polygons)) }
    }
}
