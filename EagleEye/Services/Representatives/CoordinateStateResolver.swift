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
        let placemark = try await CLGeocoder().reverseGeocodeLocation(location).first
        return try Self.stateCode(isoCountryCode: placemark?.isoCountryCode, administrativeArea: placemark?.administrativeArea)
    }

    /// The five territories, which have country codes of their own and are
    /// filed under them on Congress.gov.
    private static let territories: Set<String> = ["PR", "GU", "VI", "AS", "MP"]

    /// The postal code Congress.gov files a place's members under. Anywhere
    /// outside the United States throws: a region code abroad is often a
    /// state's too (Western Australia is "WA", Milan's province "MI"), and
    /// looking it up would name that state's members as the user's.
    static func stateCode(isoCountryCode: String?, administrativeArea: String?) throws -> String? {
        switch isoCountryCode?.uppercased() {
        case "US": return administrativeArea
        case let code? where territories.contains(code): return code
        case nil: return nil
        default: throw StateResolutionError.outsideUnitedStates
        }
    }
}

enum StateResolutionError: LocalizedError, Equatable {
    /// The location is in another country.
    case outsideUnitedStates

    var errorDescription: String? {
        switch self {
        case .outsideUnitedStates:
            String(
                localized: "Politica covers members of the U.S. Congress, and this location is outside the United States. Enter a U.S. ZIP code to see who represents it.",
                comment: "Shown in place of the user's representatives when their location is in another country."
            )
        }
    }
}
