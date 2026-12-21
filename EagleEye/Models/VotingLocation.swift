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

    /// What kind of site this is, for a callout or an unnamed site's title.
    var kindDescription: String {
        switch kind {
        case .earlyVote:
            String(localized: "Early voting site", comment: "What a dot on the map is: a place to vote early.")
        case .dropBox:
            String(localized: "Ballot drop box", comment: "What a dot on the map is: a box to drop a ballot in.")
        }
    }

    /// The site's open window as "Oct 20 – Oct 30", when the feed gave dates.
    /// Dates the feed sends in a shape other than `yyyy-MM-dd` are shown as
    /// sent rather than dropped.
    var openWindowDescription: String? {
        let ends = [startDate, endDate].compactMap { $0 }.map(Self.displayDate)
        return ends.isEmpty ? nil : ends.joined(separator: " – ")
    }

    private static let feedDateParser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func displayDate(_ raw: String) -> String {
        guard let date = feedDateParser.date(from: raw) else { return raw }
        // Formatted in UTC too, so the calendar day never shifts west of it.
        return date.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).month(.abbreviated).day())
    }

    /// Straight-line distance from `origin` in the viewer's own units — one
    /// decimal below ten units, whole numbers above, which is about as much
    /// precision as a straight line honestly carries. `nil` without a
    /// coordinate to measure.
    func distanceDescription(from origin: CLLocationCoordinate2D?) -> String? {
        guard let origin, let metres = distance(from: origin) else { return nil }
        let usesMetric = Locale.current.measurementSystem != .us
        let measurement = Measurement(value: metres, unit: UnitLength.meters)
            .converted(to: usesMetric ? .kilometers : .miles)
        return measurement.formatted(
            .measurement(
                width: .abbreviated,
                usage: .asProvided,
                numberFormatStyle: .number.precision(.fractionLength(measurement.value < 10 ? 1 : 0))
            )
        )
    }

    /// Apple Maps at the site's coordinate, labelled so the pin reads as the
    /// place rather than a bare dropped pin. `nil` without a coordinate.
    var appleMapsURL: URL? {
        guard let coordinate else { return nil }
        var components = URLComponents(string: "https://maps.apple.com/")!
        components.queryItems = [
            .init(name: "ll", value: "\(coordinate.latitude),\(coordinate.longitude)"),
            .init(name: "q", value: name ?? address),
        ]
        return components.url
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
