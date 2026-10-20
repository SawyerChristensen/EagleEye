//
//  VotingLocation.swift
//  EagleEye
//
//  A place the user can vote before Election Day: an early-voting site or a
//  ballot drop box, as reported by the Voting Information Project through
//  Google's Civic Information API (see `VotingLocationService`).
//
//  Deliberately *not* modelled here: the Election Day polling place. That one
//  is assigned by precinct — officials map ranges of street addresses to
//  precincts, and precinct lines routinely run down the middle of a street —
//  so the nearest polling place is very often somebody else's, and 24-26
//  states discard a provisional ballot cast in the wrong precinct entirely.
//  Sorting those by distance would hand people a confident wrong answer that
//  can cost them their vote, so the app links out to the state's own finder
//  instead (`PollingPlaceDirectory`).
//
//  Early-voting sites and drop boxes carry no such hazard: in the states that
//  offer them they are county-wide, so any site in the voter's county works
//  and "nearest" is a genuinely correct answer rather than a guess.
//

import CoreLocation
import Foundation

struct VotingLocation: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, Hashable {
        case earlyVote
        case dropBox
    }

    let kind: Kind
    /// Officials often leave drop boxes unnamed; the address then carries the row.
    let name: String?
    /// Single-line, already formatted for display.
    let address: String
    /// Absent for a minority of entries, which is why `distance(from:)` is
    /// optional and unplaceable sites are dropped before sorting.
    let latitude: Double?
    let longitude: Double?
    /// Free text straight from the election official, e.g. "Mon-Fri 8am-5pm".
    let hours: String?
    /// The window this site is open, when the feed gives one.
    let startDate: String?
    let endDate: String?

    /// Stable across refreshes: the same site keeps its identity so the list
    /// doesn't animate itself apart when the 24-hour cache rolls over.
    var id: String { "\(kind.rawValue)|\(name ?? "")|\(address)" }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Straight-line metres from `origin`, or `nil` when the feed gave no
    /// coordinate. Straight-line is honest here: these are "which of these is
    /// closest to me" comparisons, not turn-by-turn estimates, and the card
    /// shows the figure as an approximation.
    func distance(from origin: CLLocationCoordinate2D) -> CLLocationDistance? {
        guard let coordinate else { return nil }
        return CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            .distance(from: CLLocation(latitude: origin.latitude, longitude: origin.longitude))
    }
}

extension Array where Element == VotingLocation {
    /// The `limit` locations closest to `origin`, nearest first.
    ///
    /// Sites without a coordinate are dropped rather than sorted last: the
    /// card's whole claim is "these are the closest to you", and a row that
    /// silently isn't part of that comparison breaks the claim. Ties break on
    /// `id` so the order is stable between refreshes.
    func nearest(_ limit: Int, to origin: CLLocationCoordinate2D) -> [VotingLocation] {
        compactMap { location -> (VotingLocation, CLLocationDistance)? in
            guard let distance = location.distance(from: origin) else { return nil }
            return (location, distance)
        }
        .sorted { lhs, rhs in
            lhs.1 == rhs.1 ? lhs.0.id < rhs.0.id : lhs.1 < rhs.1
        }
        .prefix(limit)
        .map(\.0)
    }
}
