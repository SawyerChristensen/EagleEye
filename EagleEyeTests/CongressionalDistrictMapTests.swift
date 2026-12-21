//
//  CongressionalDistrictMapTests.swift
//  EagleEyeTests
//
//  The Map tab names whoever holds a district by its number, so it has to draw
//  the lines of the Congress its roster is for: the 119th's until noon Eastern
//  on January 3, 2027, the 120th's once Congress.gov lists the 120th's members
//  (which can take some days), and never one Congress's lines under the
//  other's members. Driven through a stubbed Congress.gov with the clock set.
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

struct CongressionalDistrictMapTests {

    @Test func eachRosterGetsItsOwnCongresssMap() {
        #expect(CongressionalDistrictMap.edition(forRosterOf: 119) == 119)
        #expect(CongressionalDistrictMap.edition(forRosterOf: 120) == 120)
        // Newer than anything bundled: the newest map is the best on hand.
        #expect(CongressionalDistrictMap.edition(forRosterOf: 121) == 120)
        #expect(CongressionalDistrictMap.edition(forRosterOf: 118) == 119)
    }

    /// The 2024 ACS is tabulated on the 119th's lines, so it describes every
    /// 119th district, and a 120th district only where the state kept its map.
    @Test func censusFiguresOnlyWhereTheirLinesMatchTheMap() {
        #expect(CongressionalDistrictMap.acsVintage(state: "TX", congress: 119) == 2024)
        #expect(CongressionalDistrictMap.acsVintage(state: "MI", congress: 119) == 2024)
        #expect(CongressionalDistrictMap.acsVintage(state: "MI", congress: 120) == 2024)
        #expect(CongressionalDistrictMap.acsVintage(state: "MO", congress: 120) == 2024)
        for redrawn in ["AL", "CA", "FL", "LA", "NC", "OH", "TN", "TX", "UT"] {
            #expect(CongressionalDistrictMap.acsVintage(state: redrawn, congress: 120) == nil, "\(redrawn)")
        }
        // A Congress nothing is known about yet, and one before the edition's.
        #expect(CongressionalDistrictMap.acsVintage(state: "MI", congress: 121) == nil)
        #expect(CongressionalDistrictMap.acsVintage(state: "MI", congress: 118) == nil)
    }

    @Test func aRosterIsFetchedAgainOnlyWhileItsCongressHasLeft() {
        var refresh = NationalRosterRefresh()
        let morning = eastern(2027, 1, 3, 9)
        #expect(refresh.shouldFetch(rosterCongress: nil, now: morning))
        refresh.lastAttempt = morning
        // Nothing on hand (offline at first launch): every look tries again.
        #expect(refresh.shouldFetch(rosterCongress: nil, now: eastern(2027, 1, 3, 9, 1)))
        // Still the 119th: once a session is enough.
        #expect(!refresh.shouldFetch(rosterCongress: 119, now: eastern(2027, 1, 3, 11, 59)))
        // Sworn in at noon: try for the 120th's roster, but not on every look.
        #expect(refresh.shouldFetch(rosterCongress: 119, now: eastern(2027, 1, 3, 12)))
        refresh.lastAttempt = eastern(2027, 1, 3, 12)
        #expect(!refresh.shouldFetch(rosterCongress: 119, now: eastern(2027, 1, 3, 12, 10)))
        #expect(refresh.shouldFetch(rosterCongress: 119, now: eastern(2027, 1, 3, 12, 15)))
        #expect(!refresh.shouldFetch(rosterCongress: 120, now: eastern(2027, 1, 3, 12, 15)))
    }
}

/// End to end through `NationalHouseDirectory` and `MapDataStore`, over a
/// stubbed Congress.gov. Serialized: the stub's handler is process-wide.
@MainActor
@Suite(.serialized)
struct CongressionalDistrictMapSwitchTests {
    private static let austin = CLLocationCoordinate2D(latitude: 30.27, longitude: -97.742)
    private static let kansasCity = CLLocationCoordinate2D(latitude: 39.105, longitude: -94.570)
    private static let ogden = CLLocationCoordinate2D(latitude: 41.22, longitude: -111.99)

    /// The 119th's members for the three places, as Congress.gov lists them.
    private static let members119: [MemberRow] = [
        MemberRow(id: "D000399", name: "Doggett, Lloyd", party: "Democratic", state: "Texas", district: 37),
        MemberRow(id: "C001061", name: "Cleaver, Emanuel", party: "Democratic", state: "Missouri", district: 5),
        MemberRow(id: "M001213", name: "Moore, Blake D.", party: "Republican", state: "Utah", district: 1),
    ]
    /// Stand-ins for the 120th's, on the 120th's numbers for the same places.
    private static let members120: [MemberRow] = [
        MemberRow(id: "T000010", name: "Tenth, Texas", party: "Democratic", state: "Texas", district: 10),
        MemberRow(id: "M000005", name: "Fifth, Missouri", party: "Democratic", state: "Missouri", district: 5),
        MemberRow(id: "U000002", name: "Second, Utah", party: "Republican", state: "Utah", district: 2),
    ]

    @Test func beforeNoonOnJanuaryThirdTheMapIsThe119th() async {
        let (store, requests) = await loadMap(at: eastern(2027, 1, 3, 11, 59), listing: [119: Self.members119, 120: Self.members120])
        #expect(store.districtMapCongress == 119)
        #expect(requests.congresses == [119], "the 120th isn't read before it convenes")
        expectHolders(on: store, austin: "Doggett", kansasCity: "Cleaver", ogden: "Moore")
    }

    @Test func onceThe120thIsListedTheMapIsThe120th() async {
        let (store, _) = await loadMap(at: eastern(2027, 1, 4), listing: [119: Self.members119, 120: Self.members120])
        #expect(store.districtMapCongress == 120)
        expectHolders(on: store, austin: "Tenth", kansasCity: "Fifth", ogden: "Second")
    }

    /// Congress.gov can take days to list a new Congress. The roster falls back
    /// to the 119th's, and the map has to follow the roster, not the date.
    @Test func untilThe120thIsListedThe119thsMembersKeepThe119thsLines() async {
        let (store, requests) = await loadMap(at: eastern(2027, 1, 4), listing: [119: Self.members119, 120: []])
        #expect(requests.congresses == [120, 119])
        #expect(store.districtMapCongress == 119)
        expectHolders(on: store, austin: "Doggett", kansasCity: "Cleaver", ogden: "Moore")
    }

    /// An app left open across the swearing-in moves to the new map by itself
    /// the next time the map loads, once Congress.gov has the new members.
    @Test func anAppLeftRunningMovesToThe120thWhenItIsListed() async {
        let clock = TestClock(eastern(2027, 1, 3, 9))
        let listing = Listing([119: Self.members119, 120: []])
        let (store, directory) = makeStore(clock: clock, listing: listing)
        await directory.loadIfNeeded()
        await store.matchDistrictMapToHouseRoster()
        #expect(store.districtMapCongress == 119)

        // Sworn in, but not listed yet: asks again, keeps the 119th's lines.
        clock.now = eastern(2027, 1, 3, 12, 30)
        await directory.loadIfNeeded()
        await store.matchDistrictMapToHouseRoster()
        #expect(store.districtMapCongress == 119)
        expectHolders(on: store, austin: "Doggett", kansasCity: "Cleaver", ogden: "Moore")

        // Listed; the next look after the retry interval picks it up.
        listing.rows[120] = Self.members120
        clock.now = eastern(2027, 1, 3, 12, 50)
        await directory.loadIfNeeded()
        // Between the roster changing and the new lines loading, nothing pairs.
        #expect(store.houseMembersOnDistrictMap.isEmpty)
        await store.matchDistrictMapToHouseRoster()
        #expect(store.districtMapCongress == 120)
        expectHolders(on: store, austin: "Tenth", kansasCity: "Fifth", ogden: "Second")

        // Settled: no more fetching this session.
        let before = listing.requests.count
        clock.now = eastern(2027, 1, 5)
        await directory.loadIfNeeded()
        #expect(listing.requests.count == before)
    }

    /// A roster saved by a build that didn't record its Congress is the 119th's.
    @Test func aRosterSavedByAnOlderBuildIsReadAsThe119ths() async throws {
        let defaults = try #require(UserDefaults(suiteName: "CongressionalDistrictMapSwitchTests-\(UUID().uuidString)"))
        let members = Self.members119.map(\.representative)
        defaults.set(try JSONEncoder().encode(members), forKey: "cachedNationalHouseMembers")
        let directory = NationalHouseDirectory(service: CongressService(), defaults: defaults)
        await directory.restoreCachedRoster()
        #expect(directory.congress == 119)
        #expect(directory.members.map(\.bioguideID) == members.map(\.bioguideID))
    }

    // MARK: - Helpers

    private func expectHolders(
        on store: MapDataStore, austin: String, kansasCity: String, ogden: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        for (place, surname) in [(Self.austin, austin), (Self.kansasCity, kansasCity), (Self.ogden, ogden)] {
            let district = store.district(at: place)
            let holder = district.flatMap(store.houseMember(for:))
            #expect(holder?.name.contains(surname) == true,
                    "\(district?.id ?? "no district") on the \(store.districtMapCongress ?? 0)th map: \(holder?.name ?? "nobody"), expected \(surname)",
                    sourceLocation: sourceLocation)
        }
    }

    private func loadMap(at date: Date, listing rows: [Int: [MemberRow]]) async -> (MapDataStore, Listing) {
        let listing = Listing(rows)
        let (store, directory) = makeStore(clock: TestClock(date), listing: listing)
        await directory.loadIfNeeded()
        await store.matchDistrictMapToHouseRoster()
        return (store, listing)
    }

    private func makeStore(clock: TestClock, listing: Listing) -> (MapDataStore, NationalHouseDirectory) {
        RosterStubProtocol.listing = listing
        var service = CongressService()
        service.apiKey = "test-key"
        service.session = RosterStubProtocol.makeSession()
        service.today = { clock.now }
        let defaults = UserDefaults(suiteName: "CongressionalDistrictMapSwitchTests-\(UUID().uuidString)")!
        let directory = NationalHouseDirectory(service: service, defaults: defaults)
        return (MapDataStore(nationalHouseDirectory: directory), directory)
    }
}

// MARK: - Fixtures

private func eastern(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    CongressCalendarDirectory.easternCalendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    )!
}

private struct MemberRow {
    let id: String
    let name: String
    let party: String
    let state: String
    let district: Int

    var json: String {
        #"{"bioguideId":"\#(id)","name":"\#(name)","partyName":"\#(party)","state":"\#(state)","district":\#(district),"terms":{"item":[{"chamber":"House of Representatives","startYear":2025}]}}"#
    }

    var representative: Representative {
        Representative(member: try! JSONDecoder().decode(MemberDTO.self, from: Data(json.utf8)))!
    }
}

private final class TestClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

/// What the stub serves for `/member/congress/{n}`, and what was asked of it.
private final class Listing: @unchecked Sendable {
    var rows: [Int: [MemberRow]]
    var requests: [URL] = []
    init(_ rows: [Int: [MemberRow]]) { self.rows = rows }

    var congresses: [Int] { requests.compactMap { Int($0.lastPathComponent) } }
}

/// This suite's own stub, so it can't answer another suite's requests.
private final class RosterStubProtocol: URLProtocol {
    nonisolated(unsafe) static var listing: Listing?

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RosterStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let listing = Self.listing,
              let congress = Int(url.lastPathComponent), url.path.contains("/member/congress/") else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        listing.requests.append(url)
        let offset = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "offset" }?.value.flatMap(Int.init) ?? 0
        let rows = offset == 0 ? (listing.rows[congress] ?? []) : []
        let body = Data(#"{"members":[\#(rows.map(\.json).joined(separator: ","))]}"#.utf8)
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
