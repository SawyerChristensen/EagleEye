//
//  MapFraming.swift
//  EagleEye
//
//  The region that frames a piece of map geometry, such as the user's own
//  district for the map's opening view and recenter button. Pure so
//  `MapFramingTests` can pin it without a map view.
//
//  The one subtle case is geometry that straddles the ±180° meridian. Alaska's
//  at-large district does: its Aleutian Islands run past 180° into positive
//  longitude. Taking the plain min and max longitude there gives a box about
//  359° wide centered near Greenwich, which framed Alaska users on the
//  Atlantic and made their state-tier threshold unreachably large.
//

import CoreLocation
import MapKit

enum MapFraming {
    /// The region that frames every coordinate in `points`, with each axis
    /// widened by `padding` and never narrower than `minimumSpan` degrees, or
    /// `nil` when there are no points.
    ///
    /// Points spread more than 180° of longitude apart are treated as one
    /// span across the ±180° meridian, the way `DistrictOutlineShape` already
    /// draws them, so the region is centered on the geometry itself.
    static func region(
        enclosing points: [CLLocationCoordinate2D],
        padding: Double = 1.3,
        minimumSpan: Double = 0.3
    ) -> MKCoordinateRegion? {
        guard let first = points.first else { return nil }

        var minLat = first.latitude, maxLat = first.latitude
        var minLon = first.longitude, maxLon = first.longitude
        for point in points {
            minLat = min(minLat, point.latitude)
            maxLat = max(maxLat, point.latitude)
            minLon = min(minLon, point.longitude)
            maxLon = max(maxLon, point.longitude)
        }

        if maxLon - minLon > 180 {
            // Unwrap by moving the western-hemisphere points up by 360°, so
            // Alaska's mainland (−141°) sits east of the Aleutians (+173°)
            // at 219° and the span between them is contiguous.
            minLon = .infinity
            maxLon = -.infinity
            for point in points {
                let longitude = point.longitude < 0 ? point.longitude + 360 : point.longitude
                minLon = min(minLon, longitude)
                maxLon = max(maxLon, longitude)
            }
        }

        var centerLongitude = (minLon + maxLon) / 2
        if centerLongitude > 180 { centerLongitude -= 360 }

        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: centerLongitude),
            span: MKCoordinateSpan(
                latitudeDelta: min(max((maxLat - minLat) * padding, minimumSpan), 180),
                longitudeDelta: min(max((maxLon - minLon) * padding, minimumSpan), 360)
            )
        )
    }
}
