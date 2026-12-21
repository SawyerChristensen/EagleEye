//
//  VotingLocationService.swift
//  EagleEye
//
//  Early-voting sites and ballot drop boxes near the user, from Google's Civic
//  Information API (`civicinfo/v2/voterinfo`), which serves the Voting
//  Information Project's data collected from election officials.
//
//  Three deliberate constraints shape this file:
//
//  1. It asks with a *place*, never a street address. The coordinate is
//     reverse-geocoded on-device to "City, ST ZIP" and only that is sent —
//     nothing more precise than the ZIP the app already hands to the Census
//     geocoder, so `PrivacyInfo.xcprivacy`'s "home ZIP code / coarse
//     coordinate" statement still holds exactly as written. Early-voting
//     sites and drop boxes are county-wide, so a place is all the precision
//     the answer needs. `returnAllAvailableData` asks the API for the
//     jurisdiction's sites even when it can't pin the address to a precinct,
//     which is the expected outcome for a query with no street line.
//
//  2. It drops `pollingLocations` on the floor. Election Day places are
//     assigned by precinct, our query isn't precinct-accurate, and a wrong
//     one can cost somebody their vote — see the note in `VotingLocation`.
//     The card links to the state's own finder for that instead.
//
//  3. It honours Google's 24-hour cache ceiling for voting-location data
//     (https://developers.google.com/civic-information/docs/data_guidelines),
//     which is also roughly how fast this data moves in the final fortnight.
//

import CoreLocation
import Foundation

/// What one lookup produced: the sites themselves plus the two things that
/// explain an *empty* list, so the card can say why rather than vanish.
struct VotingLocationFeed: Codable, Equatable {
    var locations: [VotingLocation] = []
    /// The precinct votes entirely by mail — an empty list is then the correct
    /// answer, not a gap in coverage.
    var isMailOnly: Bool = false
    /// The state's official "where do I vote" page, used as the card's footer
    /// link and as the whole answer for Election Day.
    var officialFinderURL: String?
    /// Name of the election these sites belong to. Not rendered — it rides
    /// along in the cache so a lookup that returned the *wrong* election's
    /// sites (a stale feed, a special election) is visible while debugging
    /// coverage, which is the likeliest failure mode here.
    var electionName: String?
}

enum VotingLocationService {
    enum ServiceError: Error, Equatable {
        case notConfigured
        case placeUnresolved
        case requestFailed(status: Int)
        case malformedResponse
    }

    /// Looks up the voting locations for `coordinate`'s jurisdiction and
    /// returns the `limit` closest, nearest first.
    static func nearest(
        _ limit: Int = 3,
        to coordinate: CLLocationCoordinate2D,
        key: String = GoogleCivicAPIKey.configured,
        geocode: (CLLocationCoordinate2D) async throws -> String? = Self.placeDescription(for:),
        session: URLSession = NetworkingSession.shared
    ) async throws -> VotingLocationFeed {
        var feed = try await lookup(near: coordinate, key: key, geocode: geocode, session: session)
        feed.locations = feed.locations.nearest(limit, to: coordinate)
        return feed
    }

    /// Looks up every voting location in `coordinate`'s jurisdiction, in the
    /// order the feed lists them. This is what the store caches: the map draws
    /// all of them, and the briefing card picks its nearest few from the same
    /// feed (`[VotingLocation].nearest`).
    ///
    /// `geocode` and `session` are injectable so tests can drive the whole path
    /// without a network or a CoreLocation daemon.
    static func lookup(
        near coordinate: CLLocationCoordinate2D,
        key: String = GoogleCivicAPIKey.configured,
        geocode: (CLLocationCoordinate2D) async throws -> String? = Self.placeDescription(for:),
        session: URLSession = NetworkingSession.shared
    ) async throws -> VotingLocationFeed {
        guard !key.isEmpty, key != GoogleCivicAPIKey.placeholder else { throw ServiceError.notConfigured }
        // `try?` flattens the geocoder's optional, so a throw and a nil
        // result both land here as the same "no place" case.
        guard let place = try? await geocode(coordinate), !place.isEmpty else {
            throw ServiceError.placeUnresolved
        }

        var components = URLComponents(string: "https://www.googleapis.com/civicinfo/v2/voterinfo")!
        components.queryItems = [
            .init(name: "key", value: key),
            .init(name: "address", value: place),
            // Without this a place-level query returns an error instead of the
            // jurisdiction's sites, since it can't resolve a street segment.
            .init(name: "returnAllAvailableData", value: "true"),
        ]
        guard let url = components.url else { throw ServiceError.malformedResponse }

        let (data, response) = try await session.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw ServiceError.requestFailed(status: status) }

        return try decode(data)
    }

    /// Reverse-geocodes to "City, ST ZIP" — deliberately no street line. Falls
    /// back to the ZIP alone, which still resolves to the right county.
    static func placeDescription(for coordinate: CLLocationCoordinate2D) async throws -> String? {
        let placemarks = try await CLGeocoder().reverseGeocodeLocation(
            CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        )
        guard let placemark = placemarks.first else { return nil }
        let city = placemark.locality ?? placemark.subAdministrativeArea
        let state = placemark.administrativeArea
        let zip = placemark.postalCode
        switch (city, state, zip) {
        case let (city?, state?, zip?): return "\(city), \(state) \(zip)"
        case let (city?, state?, nil): return "\(city), \(state)"
        case let (nil, _, zip?): return zip
        default: return nil
        }
    }

    // MARK: - Wire format

    /// Decodes the subset of `voterinfo` the card uses. Hand-rolled rather than
    /// `Codable` on the whole response because the payload is large, mostly
    /// contests and candidates the app never shows, and the pieces it does want
    /// are each optional in practice.
    static func decode(_ data: Data) throws -> VotingLocationFeed {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ServiceError.malformedResponse
        }

        var feed = VotingLocationFeed()
        feed.isMailOnly = root["mailOnly"] as? Bool ?? false
        feed.electionName = (root["election"] as? [String: Any])?["name"] as? String

        // `state` is an array of one for the US.
        if let states = root["state"] as? [[String: Any]],
           let body = states.first?["electionAdministrationBody"] as? [String: Any] {
            feed.officialFinderURL = (body["votingLocationFinderUrl"] as? String)
                ?? (body["electionInfoUrl"] as? String)
        }

        let early = (root["earlyVoteSites"] as? [[String: Any]] ?? []).compactMap { location(from: $0, kind: .earlyVote) }
        let drops = (root["dropOffLocations"] as? [[String: Any]] ?? []).compactMap { location(from: $0, kind: .dropBox) }
        // `pollingLocations` is intentionally ignored — see the file header.

        // The same site is sometimes published in both lists (a drop box
        // sitting inside an early-voting site); `VotingLocation.id` keys on
        // kind + name + address, so dedupe on address to keep one row.
        var seen = Set<String>()
        feed.locations = (early + drops).filter { seen.insert($0.address).inserted }
        return feed
    }

    private static func location(from raw: [String: Any], kind: VotingLocation.Kind) -> VotingLocation? {
        guard let address = formattedAddress(from: raw["address"] as? [String: Any]) else { return nil }
        return VotingLocation(
            kind: kind,
            name: (raw["name"] as? String)?.nonEmpty
                ?? ((raw["address"] as? [String: Any])?["locationName"] as? String)?.nonEmpty,
            address: address,
            latitude: raw["latitude"] as? Double,
            longitude: raw["longitude"] as? Double,
            hours: (raw["pollingHours"] as? String)?.nonEmpty,
            startDate: (raw["startDate"] as? String)?.nonEmpty,
            endDate: (raw["endDate"] as? String)?.nonEmpty
        )
    }

    /// Flattens `SimpleAddressType` to one display line. `locationName` is left
    /// out — it becomes the row's title, so repeating it in the address read as
    /// a stutter ("Eagle Mountain Library, Eagle Mountain Library, 1650 …").
    private static func formattedAddress(from raw: [String: Any]?) -> String? {
        guard let raw else { return nil }
        let street = ["line1", "line2", "line3"]
            .compactMap { (raw[$0] as? String)?.nonEmpty }
            .joined(separator: " ")
        let city = (raw["city"] as? String)?.nonEmpty
        let state = (raw["state"] as? String)?.nonEmpty
        let zip = (raw["zip"] as? String)?.nonEmpty
        let tail = [[city, state].compactMap { $0 }.joined(separator: ", "), zip ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let full = [street, tail].filter { !$0.isEmpty }.joined(separator: ", ")
        return full.isEmpty ? nil : full
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - Store

/// Caches one lookup on-device, within Google's 24-hour ceiling for
/// voting-location data. Mirrors `CongressCalendarLiveStore`'s shape: a
/// `cached()` read for view inits and a `refreshIfNeeded` that only touches the
/// network when the cache has aged out.
enum VotingLocationStore {
    /// v2: the cached feed holds every site in the jurisdiction (for the map's
    /// dots), not just the nearest three; a v1 cache would draw three dots.
    private static let storageKey = "votingLocations.feed.v2"
    private static let refreshedAtKey = "votingLocations.refreshedAt"

    /// Google's data guidelines cap caching of voting-location data at 24
    /// hours. Not a tuning knob — lowering it is fine, raising it is not.
    static let maxCacheAge: TimeInterval = 24 * 60 * 60

    private struct Entry: Codable {
        var feed: VotingLocationFeed
        /// Rounded coordinate the feed was fetched for, so a user who has
        /// travelled gets a fresh lookup instead of another town's drop boxes.
        var latitude: Double
        var longitude: Double
    }

    /// ~1 km of precision — enough to notice a move between jurisdictions,
    /// coarse enough that normal daily movement doesn't refetch.
    private static func gridKey(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.2f,%.2f", coordinate.latitude, coordinate.longitude)
    }

    static func cached(for coordinate: CLLocationCoordinate2D, in defaults: UserDefaults = .standard) -> VotingLocationFeed? {
        guard let data = defaults.data(forKey: storageKey),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              gridKey(.init(latitude: entry.latitude, longitude: entry.longitude)) == gridKey(coordinate) else {
            return nil
        }
        return entry.feed
    }

    /// Returns the cached feed when it's younger than `maxCacheAge` and was
    /// fetched near `coordinate`; otherwise refetches. Returns `nil` when
    /// there's no key or the lookup fails, leaving any stale cache in place so
    /// a flaky connection doesn't blank the card. The feed holds every site in
    /// the jurisdiction; callers that want the closest few take them with
    /// `[VotingLocation].nearest`.
    @discardableResult
    static func refreshIfNeeded(
        to coordinate: CLLocationCoordinate2D,
        now: Date = Date(),
        session: URLSession = NetworkingSession.shared,
        defaults: UserDefaults = .standard
    ) async -> VotingLocationFeed? {
        let fresh = now.timeIntervalSince1970 - defaults.double(forKey: refreshedAtKey) < maxCacheAge
        if fresh, let cached = cached(for: coordinate, in: defaults) { return cached }

        guard GoogleCivicAPIKey.isConfigured else { return nil }
        guard let feed = try? await VotingLocationService.lookup(near: coordinate, session: session) else {
            // Past the 24-hour ceiling with no replacement: the cache is no
            // longer ours to show, so drop it rather than serve stale sites.
            if !fresh { clear(in: defaults) }
            return nil
        }

        let entry = Entry(feed: feed, latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let data = try? JSONEncoder().encode(entry) {
            defaults.set(data, forKey: storageKey)
            defaults.set(now.timeIntervalSince1970, forKey: refreshedAtKey)
        }
        return feed
    }

    static func clear(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: refreshedAtKey)
    }
}
