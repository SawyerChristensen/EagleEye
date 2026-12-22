//
//  BundledDistrictLookup.swift
//  EagleEye
//
//  Finds the House district at a coordinate from the district lines that ship
//  with the app, so most people see their House member at once instead of
//  waiting on the Census Bureau (`CensusGeocoder`), whose servers can stall for
//  half a minute.
//
//  The bundled lines are thinned, so they're only trusted away from a border:
//  within `margin` of one this answers `nil`, and the Bureau is asked instead.
//

import CoreLocation
import Foundation

enum BundledDistrictLookup {
    /// How far inside a district a point must be, in meters. Measured
    /// 2026-12-22 against TIGERweb's exact lines for the 119th and 120th
    /// Congresses: outside `unreliableStates`, no point the bundled lines put
    /// in the wrong district is more than 2,131 m from its border there. With
    /// this margin about 80% of ZIP areas are answered, none wrongly. Measure
    /// again when `tools/congressional_districts.py` makes new files.
    static let margin: Double = 2_500

    /// States whose bundled lines stray further than `margin`: Montana's cut
    /// up to 10 km into the wrong district near Conrad.
    static let unreliableStates: Set<String> = ["MT"]

    /// The number of the district in `state` that `coordinate` falls in on
    /// `congress`'s map (`0` for an at-large seat), or `nil` if the bundled
    /// lines can't say for certain. Reads and searches off the main thread.
    static func district(
        at coordinate: CLLocationCoordinate2D, state: String, congress: Int
    ) async -> Int? {
        // Only the Congress the lines are for: a later one may have redrawn.
        guard CongressionalDistrictMap.edition(forRosterOf: congress) == congress,
              !unreliableStates.contains(state) else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let districts = BoundaryLoader.fullDetailDistricts(inState: state, congress: congress)
            return district(at: coordinate, in: districts)
        }.value
    }

    /// The one of `districts` holding `coordinate` at least `margin` from its
    /// border.
    static func district(
        at coordinate: CLLocationCoordinate2D, in districts: [BoundaryLoader.DistrictLines]
    ) -> Int? {
        let holding = districts.filter { lines in
            lines.rings.reduce(false) { MapBoundary.ringContains(coordinate, $1) ? !$0 : $0 }
        }
        guard holding.count == 1, let match = holding.first,
              distanceToBorder(from: coordinate, of: match.rings) >= margin else { return nil }
        return match.district
    }

    /// Meters from `point` to the nearest edge of `rings`, on a flat map
    /// centered on the point: accurate over the few kilometers that matter.
    static func distanceToBorder(
        from point: CLLocationCoordinate2D, of rings: [[CLLocationCoordinate2D]]
    ) -> Double {
        let metersPerLatitude = 111_000.0
        let metersPerLongitude = 111_320.0 * cos(point.latitude * .pi / 180)
        var nearest = Double.infinity
        for ring in rings {
            guard var previous = ring.last else { continue }
            for current in ring {
                let ax = (previous.longitude - point.longitude) * metersPerLongitude
                let ay = (previous.latitude - point.latitude) * metersPerLatitude
                let dx = (current.longitude - previous.longitude) * metersPerLongitude
                let dy = (current.latitude - previous.latitude) * metersPerLatitude
                let length = dx * dx + dy * dy
                let along = length > 0 ? min(1, max(0, -(ax * dx + ay * dy) / length)) : 0
                nearest = min(nearest, hypot(ax + along * dx, ay + along * dy))
                previous = current
            }
        }
        return nearest
    }
}
