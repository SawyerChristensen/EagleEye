//
//  DistrictBoundary.swift
//  EagleEye
//
//  State and congressional-district border geometry, bundled from Census
//  Bureau boundary files: states from cb_2022_us_state_20m, House districts
//  for the 119th and 120th Congresses as `CongressionalDistrictMap` describes
//  (built by `tools/congressional_districts.py`).
//

import Foundation
import CoreLocation
import MapKit

/// A single state or congressional-district boundary, ready to draw on a map.
/// A boundary can have multiple `rings` (e.g. a district with offshore islands).
struct MapBoundary: Identifiable {
    let id: String
    let state: String
    let district: Int?
    /// For a House district, the Congress whose map it's from: the same
    /// number means another place on another Congress's map. `nil` for states.
    let congress: Int?
    /// Full-detail geometry (simplified to ~110m at load) — used for
    /// hit-testing, the detail-sheet thumbnail, and drawing when zoomed in
    /// close enough that the extra vertices are actually visible.
    let rings: [[CLLocationCoordinate2D]]
    /// One full-detail `MKPolygon` per ring, ready to hand straight to MapKit as
    /// a map overlay. Built here — during boundary loading, which runs off the
    /// main thread — so the map's overlay rebuild only has to wrap these in an
    /// `MKMultiPolygon` and add them, rather than copying every district's
    /// vertices into MapKit on the main thread (the old ~2.5s map-tab stall).
    let fillPolygons: [MKPolygon]
    /// This boundary's bounding box in Mercator map-point space, precomputed
    /// so the map can cheaply cull boundaries that don't intersect the
    /// visible viewport instead of handing every one to MapKit every frame.
    let boundingBox: MKMapRect
    /// Whether every ring is free of self-crossings. MapKit can't build GPU
    /// geometry for a ring that crosses itself and draws its whole overlay
    /// on the CPU instead, so the map keeps a boundary that isn't simple in
    /// an overlay of its own rather than batching it with others. Only a
    /// few bundled districts cross themselves at full detail (see
    /// `BoundaryLoader.simplifyWithoutCrossing`).
    let isSimple: Bool

    init(
        id: String, state: String, district: Int?, congress: Int? = nil,
        rings: [[CLLocationCoordinate2D]], isSimple: Bool = true
    ) {
        self.id = id
        self.state = state
        self.district = district
        self.congress = congress
        self.rings = rings
        self.isSimple = isSimple
        // Build the overlay polygons once, here, and keep both them and the
        // bounding box derived from them (MapKit computes `boundingMapRect` in
        // optimized C). Rings with fewer than three points can't form a polygon.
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

    /// A point near the geometric middle of this boundary, used to pin a
    /// representative on the map. Uses the largest ring by area — rather than
    /// averaging every ring — so a district with small offshore islands or
    /// exclaves still centers on its mainland body. Guaranteed to fall inside
    /// that ring even when the district is strongly concave (see
    /// `interiorPoint(of:)`).
    var centroid: CLLocationCoordinate2D {
        guard let largestRing = rings.max(by: { abs(Self.signedArea($0)) < abs(Self.signedArea($1)) }) else {
            return CLLocationCoordinate2D(latitude: 0, longitude: 0)
        }
        return Self.interiorPoint(of: largestRing)
    }

    /// A human-readable label for this boundary, e.g. "California's 12th
    /// District" or "Wyoming's At-Large District".
    var displayName: String {
        let stateName = Self.stateName(for: state)
        guard let district, district != 0 else {
            return "\(stateName)'s At-Large District"
        }
        return "\(stateName)'s \(Self.ordinal(district)) District"
    }

    /// The full state/territory name for a two-letter postal code, e.g.
    /// "CA" → "California". Falls back to the code itself if unrecognized.
    static func stateName(for code: String) -> String {
        stateNames[code] ?? code
    }

    /// Full state/territory names keyed by postal code, for display purposes.
    private static let stateNames: [String: String] = [
        "AL": "Alabama", "AK": "Alaska", "AZ": "Arizona", "AR": "Arkansas",
        "CA": "California", "CO": "Colorado", "CT": "Connecticut", "DE": "Delaware",
        "DC": "District of Columbia", "FL": "Florida", "GA": "Georgia", "HI": "Hawaii",
        "ID": "Idaho", "IL": "Illinois", "IN": "Indiana", "IA": "Iowa",
        "KS": "Kansas", "KY": "Kentucky", "LA": "Louisiana", "ME": "Maine",
        "MD": "Maryland", "MA": "Massachusetts", "MI": "Michigan", "MN": "Minnesota",
        "MS": "Mississippi", "MO": "Missouri", "MT": "Montana", "NE": "Nebraska",
        "NV": "Nevada", "NH": "New Hampshire", "NJ": "New Jersey", "NM": "New Mexico",
        "NY": "New York", "NC": "North Carolina", "ND": "North Dakota", "OH": "Ohio",
        "OK": "Oklahoma", "OR": "Oregon", "PA": "Pennsylvania", "PR": "Puerto Rico",
        "RI": "Rhode Island", "SC": "South Carolina", "SD": "South Dakota", "TN": "Tennessee",
        "TX": "Texas", "UT": "Utah", "VT": "Vermont", "VA": "Virginia",
        "WA": "Washington", "WV": "West Virginia", "WI": "Wisconsin", "WY": "Wyoming",
        "AS": "American Samoa", "GU": "Guam", "MP": "Northern Mariana Islands",
        "VI": "U.S. Virgin Islands",
    ]

    /// The state capital for a two-letter postal code, e.g. "CA" → "Sacramento".
    /// Falls back to the full state name if unrecognized (e.g. a territory).
    static func capitalCity(for code: String) -> String {
        capitalCities[code] ?? stateName(for: code)
    }

    /// State capitals keyed by postal code, for the "Your Representatives"
    /// list's "In [capital city]" subheader over the governor.
    private static let capitalCities: [String: String] = [
        "AL": "Montgomery", "AK": "Juneau", "AZ": "Phoenix", "AR": "Little Rock",
        "CA": "Sacramento", "CO": "Denver", "CT": "Hartford", "DE": "Dover",
        "FL": "Tallahassee", "GA": "Atlanta", "HI": "Honolulu", "ID": "Boise",
        "IL": "Springfield", "IN": "Indianapolis", "IA": "Des Moines", "KS": "Topeka",
        "KY": "Frankfort", "LA": "Baton Rouge", "ME": "Augusta", "MD": "Annapolis",
        "MA": "Boston", "MI": "Lansing", "MN": "Saint Paul", "MS": "Jackson",
        "MO": "Jefferson City", "MT": "Helena", "NE": "Lincoln", "NV": "Carson City",
        "NH": "Concord", "NJ": "Trenton", "NM": "Santa Fe", "NY": "Albany",
        "NC": "Raleigh", "ND": "Bismarck", "OH": "Columbus", "OK": "Oklahoma City",
        "OR": "Salem", "PA": "Harrisburg", "RI": "Providence", "SC": "Columbia",
        "SD": "Pierre", "TN": "Nashville", "TX": "Austin", "UT": "Salt Lake City",
        "VT": "Montpelier", "VA": "Richmond", "WA": "Olympia", "WV": "Charleston",
        "WI": "Madison", "WY": "Cheyenne",
    ]

    private static let ordinalFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter
    }()

    private static func ordinal(_ number: Int) -> String {
        ordinalFormatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    /// Whether `point` falls inside this ring, via ray casting. Treats the
    /// ring as planar in lat/lon degrees, which is accurate enough for
    /// hit-testing a map tap against a district boundary.
    static func ringContains(_ point: CLLocationCoordinate2D, _ ring: [CLLocationCoordinate2D]) -> Bool {
        guard ring.count > 2 else { return false }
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

    /// Whether `point` falls inside this boundary. Holes are bundled as rings
    /// of their own, so a point inside an odd number of rings is inside: one
    /// in a hole (a district wholly surrounded by this one) is in two.
    func contains(_ point: CLLocationCoordinate2D) -> Bool {
        rings.reduce(false) { inside, ring in Self.ringContains(point, ring) ? !inside : inside }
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

    /// A point that is guaranteed to lie inside `ring`, as close to its visual
    /// middle as is cheap to get. The area-weighted `centroid` is used whenever
    /// it actually falls within the ring, but for a strongly concave district —
    /// e.g. one shaped like a "U" wrapping around another district — the
    /// centroid can land in the enclosed gap, which belongs to a *different*
    /// district, pinning the representative outside their own seat. In that
    /// case fall back to the midpoint of the widest interior horizontal span,
    /// scanning a handful of latitudes across the ring's bounding box.
    static func interiorPoint(of ring: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D {
        let center = centroid(of: ring)
        if ringContains(center, ring) { return center }

        let latitudes = ring.map(\.latitude)
        guard ring.count > 2,
              let minLat = latitudes.min(), let maxLat = latitudes.max(),
              maxLat > minLat else { return center }

        let rows = 32
        var best: (width: Double, point: CLLocationCoordinate2D)?
        for step in 1..<rows {
            let lat = minLat + (maxLat - minLat) * Double(step) / Double(rows)
            var crossings: [Double] = []
            var j = ring.count - 1
            for i in 0..<ring.count {
                let pi = ring[i]
                let pj = ring[j]
                if (pi.latitude > lat) != (pj.latitude > lat) {
                    let t = (lat - pi.latitude) / (pj.latitude - pi.latitude)
                    crossings.append(pi.longitude + t * (pj.longitude - pi.longitude))
                }
                j = i
            }
            crossings.sort()
            var k = 0
            while k + 1 < crossings.count {
                let width = crossings[k + 1] - crossings[k]
                if width > (best?.width ?? -1) {
                    let lon = (crossings[k] + crossings[k + 1]) / 2
                    best = (width, CLLocationCoordinate2D(latitude: lat, longitude: lon))
                }
                k += 2
            }
        }
        return best?.point ?? center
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

private struct BoundaryFeatureDTO: Codable {
    let id: String
    let state: String
    let district: Int?
    let rings: [[[Double]]]
    /// Written only by the simplified cache, and only as `false`: absent
    /// means simple. The bundled files don't carry it.
    var simple: Bool? = nil
}

private struct BoundaryCollectionDTO: Codable {
    let features: [BoundaryFeatureDTO]
}

/// Loads bundled boundary geometry. Parsing ~180k coordinate pairs takes a
/// noticeable moment, so callers should run this off the main thread.
///
/// Rendering that many vertices as MapKit overlays nationwide at once is
/// what drove the map's memory footprint over the OS limit (EXC_RESOURCE
/// high-watermark crash), so every ring is simplified with the
/// Douglas-Peucker algorithm on load. A tolerance of ~110m is imperceptible
/// at the zoom levels this map is used at, but cuts the vertex count
/// dramatically since the bundled Census cartographic files are far denser
/// than the app needs.
enum BoundaryLoader {
    private static let simplificationTolerance = 0.001 // degrees, ≈110m

    static func loadStates() -> [MapBoundary] {
        load(resource: "StateBoundaries")
    }

    /// The House districts as `congress`'s map draws them (see
    /// `CongressionalDistrictMap.edition(forRosterOf:)` for which map that is).
    static func loadDistricts(congress: Int = CongressionalDistrictMap.newestCongress) -> [MapBoundary] {
        districts(congress: congress) { load(resource: $0, congress: $1) }
    }

    // MARK: - Disk-cached loading

    /// Bumped when the on-load simplification changes, so a stale cache from an
    /// older build is ignored rather than decoded into the wrong geometry.
    /// 2: rings that simplifying made cross themselves are thinned less.
    private static let cacheVersion = 2

    /// Same as `loadStates()`, but decodes the persisted thinned geometry when
    /// available so later launches skip the expensive bundle parse + simplify.
    static func loadStatesCached() -> [MapBoundary] {
        loadCached(resource: "StateBoundaries")
    }

    /// Same as `loadDistricts(congress:)`, backed by the on-disk simplified cache.
    static func loadDistrictsCached(congress: Int) -> [MapBoundary] {
        districts(congress: congress) { loadCached(resource: $0, congress: $1) }
    }

    /// The newest map in full, with an older Congress's states laid over it
    /// where they had other lines.
    private static func districts(
        congress: Int, load: (_ resource: String, _ congress: Int) -> [MapBoundary]
    ) -> [MapBoundary] {
        let edition = CongressionalDistrictMap.edition(forRosterOf: congress)
        let newest = load(CongressionalDistrictMap.resource(for: CongressionalDistrictMap.newestCongress), edition)
        guard edition != CongressionalDistrictMap.newestCongress else { return newest }
        let older = load(CongressionalDistrictMap.resource(for: edition), edition)
        let patched = Set(older.map(\.state))
        return (newest.filter { !patched.contains($0.state) } + older).sorted { $0.id < $1.id }
    }

    /// Returns the simplified boundaries from the Caches directory when a
    /// version-matched file exists; otherwise runs the full bundle parse +
    /// Douglas-Peucker pass once and persists the thinned result for next time.
    /// Runs entirely off the main thread (callers dispatch it to a background
    /// task); the cache is derived from immutable bundled files, so it only
    /// needs invalidating across app versions via `cacheVersion`.
    private static func loadCached(resource: String, congress: Int? = nil) -> [MapBoundary] {
        if let url = cacheURL(for: resource),
           let data = try? Data(contentsOf: url),
           let collection = try? JSONDecoder().decode(BoundaryCollectionDTO.self, from: data) {
            return collection.features.map { makeBoundary(from: $0, congress: congress) }
        }
        let boundaries = load(resource: resource, congress: congress)
        persist(boundaries, for: resource)
        return boundaries
    }

    // MARK: - Full detail

    /// A district's lines exactly as bundled, for `BundledDistrictLookup`.
    struct DistrictLines: Sendable {
        let district: Int
        let rings: [[CLLocationCoordinate2D]]
    }

    /// One state's districts on `congress`'s map, not thinned any further than
    /// the bundled file is: the map's own copy is, for drawing.
    static func fullDetailDistricts(inState state: String, congress: Int) -> [DistrictLines] {
        func lines(_ edition: Int) -> [DistrictLines] {
            guard let url = Bundle.main.url(
                      forResource: CongressionalDistrictMap.resource(for: edition), withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let collection = try? JSONDecoder().decode(BoundaryCollectionDTO.self, from: data) else { return [] }
            return collection.features.filter { $0.state == state }.compactMap { feature in
                feature.district.map { number in
                    DistrictLines(district: number, rings: feature.rings.map { ring in
                        ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
                    })
                }
            }
        }
        // An older Congress's file holds only the states that redrew since.
        let edition = CongressionalDistrictMap.edition(forRosterOf: congress)
        let own = lines(edition)
        guard own.isEmpty, edition != CongressionalDistrictMap.newestCongress else { return own }
        return lines(CongressionalDistrictMap.newestCongress)
    }

    private static func makeBoundary(from feature: BoundaryFeatureDTO, congress: Int?) -> MapBoundary {
        MapBoundary(
            id: feature.id,
            state: feature.state,
            district: feature.district,
            congress: congress,
            rings: feature.rings.map { ring in
                ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
            },
            isSimple: feature.simple ?? true
        )
    }

    /// Named for the bundled file's size as well as `cacheVersion`, so new
    /// data under the same resource name (a redrawn House map) is never
    /// answered from the old one's cache.
    private static func cacheURL(for resource: String) -> URL? {
        guard let bundled = Bundle.main.url(forResource: resource, withExtension: "json"),
              let size = try? bundled.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              let dir = try? FileManager.default.url(
                  for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
              ) else { return nil }
        return dir.appendingPathComponent("\(resource)-\(size)-simplified-v\(cacheVersion).json")
    }

    /// Deletes caches of `resource` other than `current`, left by older data.
    private static func removeStaleCaches(of resource: String, keeping current: URL) {
        let dir = current.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        for name in names where name.hasPrefix("\(resource)-") && name != current.lastPathComponent {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
    }

    /// Writes the already-simplified rings back out in the same `[lng, lat]`
    /// shape the bundle uses, so `loadCached` can round-trip them cheaply.
    private static func persist(_ boundaries: [MapBoundary], for resource: String) {
        guard !boundaries.isEmpty, let url = cacheURL(for: resource) else { return }
        let collection = BoundaryCollectionDTO(features: boundaries.map { boundary in
            BoundaryFeatureDTO(
                id: boundary.id,
                state: boundary.state,
                district: boundary.district,
                rings: boundary.rings.map { ring in ring.map { [$0.longitude, $0.latitude] } },
                simple: boundary.isSimple ? nil : false
            )
        })
        if let data = try? JSONEncoder().encode(collection) {
            try? data.write(to: url, options: .atomic)
        }
        removeStaleCaches(of: resource, keeping: url)
    }

    private static func load(resource: String, congress: Int? = nil) -> [MapBoundary] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let collection = try? JSONDecoder().decode(BoundaryCollectionDTO.self, from: data) else {
            return []
        }
        return collection.features.map { feature in
            let rings = feature.rings.map { ring in
                simplifyWithoutCrossing(ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) })
            }
            return MapBoundary(
                id: feature.id,
                state: feature.state,
                district: feature.district,
                congress: congress,
                rings: rings.map(\.ring),
                isSimple: rings.allSatisfy(\.isSimple)
            )
        }
    }

    /// Simplifies a ring at `simplificationTolerance`, unless that makes it
    /// cross itself: Douglas-Peucker can fold a ring over where two stretches
    /// of border run closer together than the tolerance (a narrow inlet, a
    /// district that nearly pinches in two). MapKit can't build GPU geometry
    /// for a ring that crosses itself and draws the whole overlay holding it
    /// on the CPU, tile by tile, which is slow. Such a ring is thinned at a
    /// finer tolerance instead, or kept at full detail; one that crosses
    /// itself even at full detail (a few in the Census files do) comes back
    /// simplified as usual and marked not simple.
    static func simplifyWithoutCrossing(
        _ ring: [CLLocationCoordinate2D]
    ) -> (ring: [CLLocationCoordinate2D], isSimple: Bool) {
        let simplified = simplify(ring, tolerance: simplificationTolerance)
        guard ringCrossesItself(simplified) else { return (simplified, true) }
        for tolerance in [simplificationTolerance / 2, simplificationTolerance / 4] {
            let finer = simplify(ring, tolerance: tolerance)
            if !ringCrossesItself(finer) { return (finer, true) }
        }
        if !ringCrossesItself(ring) { return (ring, true) }
        return (simplified, false)
    }

    /// Whether two non-adjacent edges of `ring` properly cross: each passes
    /// strictly through the other. Edges that only touch at a point don't
    /// count. A closing point equal to the first is ignored, and the ring is
    /// treated as closed either way. Edges are bucketed into a grid over the
    /// ring's bounding box so only edges sharing a cell are compared.
    static func ringCrossesItself(_ ring: [CLLocationCoordinate2D]) -> Bool {
        var points = ring
        if points.count > 1, let first = points.first, let last = points.last,
           first.latitude == last.latitude, first.longitude == last.longitude {
            points.removeLast()
        }
        let count = points.count
        guard count > 3 else { return false }

        var minX = Double.infinity, maxX = -Double.infinity
        var minY = Double.infinity, maxY = -Double.infinity
        for point in points {
            minX = min(minX, point.longitude); maxX = max(maxX, point.longitude)
            minY = min(minY, point.latitude); maxY = max(maxY, point.latitude)
        }
        // About one edge per cell on average, at most 256 cells a side.
        let side = max(1, min(256, Int(Double(count).squareRoot())))
        let cellWidth = max((maxX - minX) / Double(side), .leastNonzeroMagnitude)
        let cellHeight = max((maxY - minY) / Double(side), .leastNonzeroMagnitude)
        func column(_ x: Double) -> Int { min(side - 1, Int((x - minX) / cellWidth)) }
        func row(_ y: Double) -> Int { min(side - 1, Int((y - minY) / cellHeight)) }

        var cells = [[Int]](repeating: [], count: side * side)
        for edge in 0..<count {
            let a = points[edge], b = points[(edge + 1) % count]
            for x in column(min(a.longitude, b.longitude))...column(max(a.longitude, b.longitude)) {
                for y in row(min(a.latitude, b.latitude))...row(max(a.latitude, b.latitude)) {
                    cells[y * side + x].append(edge)
                }
            }
        }

        func turn(_ p: CLLocationCoordinate2D, _ q: CLLocationCoordinate2D, _ r: CLLocationCoordinate2D) -> Int {
            let cross = (q.longitude - p.longitude) * (r.latitude - p.latitude)
                - (q.latitude - p.latitude) * (r.longitude - p.longitude)
            return cross > 0 ? 1 : (cross < 0 ? -1 : 0)
        }
        for edges in cells where edges.count > 1 {
            for i in 0..<(edges.count - 1) {
                let e = edges[i]
                let a = points[e], b = points[(e + 1) % count]
                for f in edges[(i + 1)...] {
                    // Neighbouring edges share an endpoint, so never cross.
                    let gap = abs(e - f)
                    guard gap > 1, gap < count - 1 else { continue }
                    let c = points[f], d = points[(f + 1) % count]
                    if turn(a, b, c) * turn(a, b, d) < 0 && turn(c, d, a) * turn(c, d, b) < 0 {
                        return true
                    }
                }
            }
        }
        return false
    }

    /// Reduces a ring's vertex count with the Douglas-Peucker algorithm,
    /// dropping points that fall within `tolerance` (in degrees) of the
    /// line between their neighbors while preserving the ring's shape.
    /// Exposed (not `private`) so callers needing an even coarser pass — e.g.
    /// the map's world-mask cutouts, which are just a wash and never stroked
    /// or hit-tested — can re-simplify already-loaded rings on top of the
    /// standard tolerance applied at load time.
    static func simplify(_ points: [CLLocationCoordinate2D], tolerance: Double) -> [CLLocationCoordinate2D] {
        guard points.count > 2 else { return points }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        
        // Square the tolerance once up front
        let toleranceSquared = tolerance * tolerance
        
        simplifySegment(points, 0, points.count - 1, toleranceSquared, &keep)
        return points.indices.compactMap { keep[$0] ? points[$0] : nil }
    }

    private static func simplifySegment(
        _ points: [CLLocationCoordinate2D],
        _ start: Int,
        _ end: Int,
        _ toleranceSquared: Double, // Now passing the squared tolerance
        _ keep: inout [Bool]
    ) {
        guard end > start + 1 else { return }
        var maxDistanceSquared = 0.0
        var farthestIndex = start
        
        for i in (start + 1)..<end {
            let distanceSquared = perpendicularDistanceSquared(points[i], points[start], points[end])
            if distanceSquared > maxDistanceSquared {
                maxDistanceSquared = distanceSquared
                farthestIndex = i
            }
        }
        
        // Compare squared distance against squared tolerance
        if maxDistanceSquared > toleranceSquared {
            keep[farthestIndex] = true
            simplifySegment(points, start, farthestIndex, toleranceSquared, &keep)
            simplifySegment(points, farthestIndex, end, toleranceSquared, &keep)
        }
    }

    /// Squared distance from `point` to the line through `lineStart`/`lineEnd`.
    /// Returning the squared value avoids expensive square root calculations during heavy recursion.
    private static func perpendicularDistanceSquared(
        _ point: CLLocationCoordinate2D,
        _ lineStart: CLLocationCoordinate2D,
        _ lineEnd: CLLocationCoordinate2D
    ) -> Double {
        let dx = lineEnd.longitude - lineStart.longitude
        let dy = lineEnd.latitude - lineStart.latitude
        let lengthSquared = dx * dx + dy * dy
        
        guard lengthSquared > .ulpOfOne else {
            let ddx = point.longitude - lineStart.longitude
            let ddy = point.latitude - lineStart.latitude
            return ddx * ddx + ddy * ddy
        }
        
        let cross = dx * (lineStart.latitude - point.latitude) - dy * (lineStart.longitude - point.longitude)
        
        // Return the squared result: (cross / sqrt(lengthSquared))^2 -> cross^2 / lengthSquared
        return (cross * cross) / lengthSquared
    }
}
