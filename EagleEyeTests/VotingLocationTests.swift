//
//  VotingLocationTests.swift
//  EagleEyeTests
//
//  Covers the "Voting near you" lookup end to end:
//
//    • `nearest(_:to:)` orders by true distance, caps at the limit, drops
//      entries the feed gave no coordinate for (the card claims "closest to
//      you", so a row outside that comparison can't be in it), and breaks ties
//      deterministically so the list doesn't reshuffle between refreshes;
//    • the decoder reads `earlyVoteSites` and `dropOffLocations`, carries
//      `mailOnly` and the state's official finder URL, dedupes a drop box
//      published at the same address as an early-voting site, and — the load
//      bearing one — **ignores `pollingLocations` entirely**, because Election
//      Day places are precinct-assigned and this lookup is not precinct-
//      accurate (see `VotingLocation`'s header);
//    • the request itself sends a place, never a street line, and sets
//      `returnAllAvailableData` so a place-level query returns the
//      jurisdiction's sites instead of an unmatched-address error;
//    • a placeholder key short-circuits before any request, and a non-2xx
//      surfaces as `requestFailed`.
//
//  Uses its own `URLProtocol` rather than the shared `StubURLProtocol`: that
//  one's handler is process-wide and Swift Testing runs suites in parallel.
//

import CoreLocation
import Foundation
import Testing
@testable import Politica

// MARK: - Stub transport

private final class VotingStubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (Int, Data))?

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [VotingStubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { handler != nil }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        do {
            let (status, body) = try handler(request)
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://stub.invalid")!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

// MARK: - Distance ordering

struct VotingLocationNearestTests {

    private static func site(_ name: String, lat: Double?, lon: Double?, kind: VotingLocation.Kind = .earlyVote) -> VotingLocation {
        VotingLocation(
            kind: kind, name: name, address: "\(name) address",
            latitude: lat, longitude: lon, hours: nil, startDate: nil, endDate: nil
        )
    }

    /// Eagle Mountain, UT — the origin every case below measures from.
    private static let origin = CLLocationCoordinate2D(latitude: 40.3100, longitude: -112.0050)

    @Test func ordersByDistanceAndCapsAtLimit() {
        let locations = [
            Self.site("far", lat: 40.6000, lon: -112.0050),
            Self.site("near", lat: 40.3110, lon: -112.0050),
            Self.site("middle", lat: 40.3500, lon: -112.0050),
            Self.site("furthest", lat: 41.0000, lon: -112.0050),
        ]
        let nearest = locations.nearest(3, to: Self.origin)
        #expect(nearest.compactMap(\.name) == ["near", "middle", "far"])
    }

    @Test func dropsLocationsWithoutACoordinate() {
        let locations = [
            Self.site("placed", lat: 40.3110, lon: -112.0050),
            Self.site("unplaced", lat: nil, lon: nil),
            Self.site("half", lat: 40.31, lon: nil),
        ]
        let nearest = locations.nearest(3, to: Self.origin)
        #expect(nearest.compactMap(\.name) == ["placed"])
    }

    @Test func breaksTiesDeterministically() {
        let a = Self.site("alpha", lat: 40.3110, lon: -112.0050)
        let b = Self.site("beta", lat: 40.3110, lon: -112.0050)
        #expect([a, b].nearest(2, to: Self.origin).compactMap(\.name) == [b, a].nearest(2, to: Self.origin).compactMap(\.name))
    }

    @Test func returnsEverythingWhenFewerThanTheLimit() {
        let locations = [Self.site("only", lat: 40.3110, lon: -112.0050)]
        #expect(locations.nearest(3, to: Self.origin).count == 1)
    }

    @Test func distanceIsNilWithoutACoordinate() {
        #expect(Self.site("unplaced", lat: nil, lon: nil).distance(from: Self.origin) == nil)
    }
}

// MARK: - Decoding

struct VotingLocationDecodingTests {

    /// Shaped like a real `voterinfo` body, including a `pollingLocations`
    /// entry that must not survive decoding.
    private static let body = """
    {
      "kind": "civicinfo#voterInfoResponse",
      "election": { "id": "9000", "name": "U.S. Midterm General Election" },
      "mailOnly": false,
      "pollingLocations": [
        { "address": { "locationName": "Precinct 12 - Fire Station", "line1": "100 Engine Way", "city": "Eagle Mountain", "state": "UT", "zip": "84005" },
          "latitude": 40.3000, "longitude": -112.0000 }
      ],
      "earlyVoteSites": [
        { "name": "Eagle Mountain Library",
          "address": { "line1": "1650 E Stagecoach Run", "city": "Eagle Mountain", "state": "UT", "zip": "84005" },
          "pollingHours": "Mon-Fri 8am-5pm", "startDate": "2026-10-20", "endDate": "2026-10-30",
          "latitude": 40.3141, "longitude": -112.0069 },
        { "address": { "locationName": "County Clerk", "line1": "100 E Center St", "city": "Provo", "state": "UT", "zip": "84606" },
          "latitude": 40.2338, "longitude": -111.6585 }
      ],
      "dropOffLocations": [
        { "name": "City Hall Drop Box",
          "address": { "line1": "1650 E Stagecoach Run", "city": "Eagle Mountain", "state": "UT", "zip": "84005" },
          "latitude": 40.3141, "longitude": -112.0069 }
      ],
      "state": [
        { "name": "Utah",
          "electionAdministrationBody": {
            "name": "Utah Lt. Governor's Office",
            "votingLocationFinderUrl": "https://vote.utah.gov/find",
            "electionInfoUrl": "https://vote.utah.gov"
          } }
      ]
    }
    """

    private static func decoded() throws -> VotingLocationFeed {
        try VotingLocationService.decode(Data(body.utf8))
    }

    @Test func ignoresElectionDayPollingLocations() throws {
        let feed = try Self.decoded()
        #expect(!feed.locations.contains { $0.address.contains("Engine Way") })
        #expect(!feed.locations.contains { $0.name == "Precinct 12 - Fire Station" })
    }

    @Test func readsEarlyVoteSitesAndDropBoxes() throws {
        let feed = try Self.decoded()
        #expect(feed.locations.contains { $0.name == "Eagle Mountain Library" && $0.kind == .earlyVote })
        #expect(feed.locations.contains { $0.name == "County Clerk" && $0.kind == .earlyVote })
    }

    @Test func dedupesADropBoxPublishedAtAnEarlyVotingSite() throws {
        let feed = try Self.decoded()
        let atStagecoach = feed.locations.filter { $0.address.contains("Stagecoach") }
        #expect(atStagecoach.count == 1)
        // The early-voting entry is listed first, so it's the one kept.
        #expect(atStagecoach.first?.kind == .earlyVote)
    }

    @Test func fallsBackToLocationNameWhenNameIsAbsent() throws {
        let feed = try Self.decoded()
        let clerk = feed.locations.first { $0.address.contains("100 E Center") }
        #expect(clerk?.name == "County Clerk")
    }

    @Test func addressOmitsTheLocationNameToAvoidAStutter() throws {
        let feed = try Self.decoded()
        let clerk = feed.locations.first { $0.name == "County Clerk" }
        #expect(clerk?.address == "100 E Center St, Provo, UT 84606")
    }

    @Test func carriesHoursWindowAndElectionName() throws {
        let feed = try Self.decoded()
        let library = feed.locations.first { $0.name == "Eagle Mountain Library" }
        #expect(library?.hours == "Mon-Fri 8am-5pm")
        #expect(library?.startDate == "2026-10-20")
        #expect(library?.endDate == "2026-10-30")
        #expect(feed.electionName == "U.S. Midterm General Election")
    }

    @Test func prefersTheVotingLocationFinderURL() throws {
        #expect(try Self.decoded().officialFinderURL == "https://vote.utah.gov/find")
    }

    @Test func fallsBackToElectionInfoURLWhenNoFinderIsPublished() throws {
        let body = """
        { "state": [ { "electionAdministrationBody": { "electionInfoUrl": "https://vote.utah.gov" } } ] }
        """
        let feed = try VotingLocationService.decode(Data(body.utf8))
        #expect(feed.officialFinderURL == "https://vote.utah.gov")
    }

    @Test func readsMailOnlyPrecincts() throws {
        let body = #"{ "mailOnly": true, "earlyVoteSites": [] }"#
        let feed = try VotingLocationService.decode(Data(body.utf8))
        #expect(feed.isMailOnly)
        #expect(feed.locations.isEmpty)
    }

    @Test func emptyResponseDecodesToAnEmptyFeed() throws {
        let feed = try VotingLocationService.decode(Data("{}".utf8))
        #expect(feed.locations.isEmpty)
        #expect(!feed.isMailOnly)
        #expect(feed.officialFinderURL == nil)
    }

    @Test func malformedBodyThrows() {
        #expect(throws: VotingLocationService.ServiceError.malformedResponse) {
            try VotingLocationService.decode(Data("not json".utf8))
        }
    }

    @Test func aLocationWithNoAddressIsDropped() throws {
        let body = #"{ "earlyVoteSites": [ { "name": "Nowhere", "latitude": 40.0, "longitude": -112.0 } ] }"#
        #expect(try VotingLocationService.decode(Data(body.utf8)).locations.isEmpty)
    }
}

// MARK: - Request shape

@Suite(.serialized)
struct VotingLocationRequestTests {

    private static let origin = CLLocationCoordinate2D(latitude: 40.3100, longitude: -112.0050)

    private static let body = """
    {
      "earlyVoteSites": [
        { "name": "far", "address": { "line1": "3 Far Rd", "city": "Provo", "state": "UT", "zip": "84606" },
          "latitude": 40.2338, "longitude": -111.6585 },
        { "name": "near", "address": { "line1": "1 Near Rd", "city": "Eagle Mountain", "state": "UT", "zip": "84005" },
          "latitude": 40.3110, "longitude": -112.0050 },
        { "name": "middle", "address": { "line1": "2 Mid Rd", "city": "Lehi", "state": "UT", "zip": "84043" },
          "latitude": 40.3500, "longitude": -112.0050 },
        { "name": "furthest", "address": { "line1": "4 Away Rd", "city": "Ogden", "state": "UT", "zip": "84401" },
          "latitude": 41.2230, "longitude": -111.9738 }
      ]
    }
    """

    /// Runs one lookup against the stub and hands back both the feed and the
    /// URL the service asked for.
    private static func lookup(
        limit: Int = 3,
        key: String = "test-key",
        place: String? = "Eagle Mountain, UT 84005",
        status: Int = 200,
        body: String = body
    ) async throws -> (feed: VotingLocationFeed, url: URL?) {
        nonisolated(unsafe) var seen: URL?
        VotingStubURLProtocol.handler = { request in
            seen = request.url
            return (status, Data(body.utf8))
        }
        defer { VotingStubURLProtocol.handler = nil }

        let feed = try await VotingLocationService.nearest(
            limit,
            to: origin,
            key: key,
            geocode: { _ in place },
            session: VotingStubURLProtocol.makeSession()
        )
        return (feed, seen)
    }

    @Test func sendsAPlaceNeverAStreetAddress() async throws {
        let (_, url) = try await Self.lookup()
        let address = URLComponents(url: try #require(url), resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "address" }?.value
        #expect(address == "Eagle Mountain, UT 84005")
        // The privacy claim this feature rests on: nothing with a street
        // number leaves the device.
        #expect(address?.rangeOfCharacter(from: .decimalDigits) != nil) // the ZIP
        #expect(address?.contains("Stagecoach") == false)
    }

    @Test func asksForAllAvailableDataSoAPlaceLevelQueryResolves() async throws {
        let (_, url) = try await Self.lookup()
        let items = URLComponents(url: try #require(url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.contains { $0.name == "returnAllAvailableData" && $0.value == "true" })
        #expect(items.contains { $0.name == "key" && $0.value == "test-key" })
    }

    @Test func returnsTheNearestThree() async throws {
        let (feed, _) = try await Self.lookup()
        #expect(feed.locations.compactMap(\.name) == ["near", "middle", "far"])
    }

    @Test func placeholderKeyShortCircuitsBeforeAnyRequest() async {
        await #expect(throws: VotingLocationService.ServiceError.notConfigured) {
            _ = try await VotingLocationService.nearest(
                3, to: Self.origin, key: GoogleCivicAPIKey.placeholder,
                geocode: { _ in "Eagle Mountain, UT 84005" },
                session: VotingStubURLProtocol.makeSession()
            )
        }
    }

    @Test func unresolvablePlaceThrows() async {
        await #expect(throws: VotingLocationService.ServiceError.placeUnresolved) {
            _ = try await VotingLocationService.nearest(
                3, to: Self.origin, key: "test-key",
                geocode: { _ in nil },
                session: VotingStubURLProtocol.makeSession()
            )
        }
    }

    @Test func nonSuccessStatusSurfacesAsRequestFailed() async {
        await #expect(throws: VotingLocationService.ServiceError.requestFailed(status: 403)) {
            _ = try await Self.lookup(status: 403, body: "{}")
        }
    }
}
