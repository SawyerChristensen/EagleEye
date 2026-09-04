//
//  CoordinateStateResolver.swift
//  EagleEye
//
//  The coordinate → state postal code seam used by `RepresentativesStore`.
//

import Foundation
import CoreLocation

/// Resolves a coordinate into its two-letter U.S. state postal code. Wrapping
/// `CLGeocoder.reverseGeocodeLocation` behind a protocol lets `loadDelegation(at:)`
/// be driven end-to-end in tests without CoreLocation.
protocol CoordinateStateResolver: Sendable {
    /// The `administrativeArea` (state postal code) for the placemark at
    /// `coordinate`, or `nil` when the reverse lookup yields no usable state.
    func stateCode(at coordinate: CLLocationCoordinate2D) async throws -> String?
}

/// The live implementation, backed by `CLGeocoder`.
struct CoreLocationStateResolver: CoordinateStateResolver {
    func stateCode(at coordinate: CLLocationCoordinate2D) async throws -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let placemarks = try await CLGeocoder().reverseGeocodeLocation(location)
        return placemarks.first?.administrativeArea
    }
}
