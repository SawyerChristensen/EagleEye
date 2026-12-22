//
//  RepresentativesStoreLoadDelegationTests.swift
//  EagleEyeTests
//
//  Drives `RepresentativesStore.loadDelegation(at:)` end-to-end — the full
//  coordinate → state → district → delegation chain — with every network hop
//  served from fixtures: the coordinate → state hop through an injected
//  `CoordinateStateResolver` stub, and the Census district lookup + Congress.gov
//  roster (plus all of the enrichment services) through `StubURLProtocol`.
//
//  The in-memory `delegation(from:district:)` seam is covered separately in
//  `RepresentativesStoreTests`; this file pins how the store stitches the hops
//  together: the happy path, a geocoder miss, a state-resolution failure, and a
//  missing Congress.gov key.
//
//  `.serialized` because `StubURLProtocol.handler` is process-wide and the tests
//  share one delegation cache.
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

@Suite(.serialized)
struct RepresentativesStoreLoadDelegationTests {

    // MARK: - Fixtures

    private let coordinate = CLLocationCoordinate2D(latitude: 38.58, longitude: -121.49)

    /// A Congress.gov `/member/congress/{congress}/{state}` roster page: two
    /// California senators and House members for districts 3, 7 and 11.
    private let californiaRoster = """
    {"members":[
      {"bioguideId":"S001","name":"Padilla, Alex","partyName":"Democratic",
       "state":"California","district":null,"depiction":null,
       "terms":{"item":[{"chamber":"Senate","startYear":2021,"endYear":2027}]}},
      {"bioguideId":"S002","name":"Schiff, Adam","partyName":"Democratic",
       "state":"California","district":null,"depiction":null,
       "terms":{"item":[{"chamber":"Senate","startYear":2025,"endYear":2031}]}},
      {"bioguideId":"H003","name":"Matsui, Doris","partyName":"Democratic",
       "state":"California","district":3,"depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2023,"endYear":2025}]}},
      {"bioguideId":"H007","name":"Bera, Ami","partyName":"Democratic",
       "state":"California","district":7,"depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2023,"endYear":2025}]}},
      {"bioguideId":"H011","name":"Pelosi, Nancy","partyName":"Democratic",
       "state":"California","district":11,"depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2023,"endYear":2025}]}}
    ]}
    """

    private func districtLayer(_ number: Int) -> String {
        """
        {"result":{"geographies":{"119th Congressional Districts":
          [{"BASENAME":"\(number)","NAME":"Congressional District \(number)"}]}}}
        """
    }

    /// A Census response that resolves no congressional-district layer, so
    /// `CensusGeocoder.congressionalDistrict(at:)` comes back `nil`.
    private let noDistrictLayer = #"{"result":{"geographies":{}}}"#

    // MARK: - Wiring

    /// This suite's own storage. Other suites clear the standard defaults'
    /// cached delegation, and run at the same time.
    private static let defaults = UserDefaults(suiteName: "RepresentativesStoreLoadDelegationTests")!

    /// Routes every stubbed request: the Congress.gov roster, the Census
    /// geocoder, and a benign `{}` for every enrichment call so those degrade to
    /// "no data" without touching the network.
    private func installRoutes(roster: String, census: String) {
        installRoutes(census: { _ in census }, roster: { _ in roster })
    }

    private func tearDown() {
        StubURLProtocol.handler = nil
        Self.defaults.removeObject(forKey: "cachedDelegation")
    }

    @MainActor
    private func makeStore(
        apiKey: String = "test-key",
        resolver: CoordinateStateResolver = FixedStateResolver(resolved: "CA"),
        on today: Date = RepresentativesStoreLoadDelegationTests.december2026,
        retryPauses: [Duration] = [.milliseconds(1), .milliseconds(1)],
        bundledDistrict: @escaping RepresentativesStore.BundledDistrict = { _, _, _ in nil }
    ) -> RepresentativesStore {
        let session = StubURLProtocol.makeSession()

        var congress = CongressService()
        congress.apiKey = apiKey
        congress.session = session
        congress.senateService.session = session
        congress.today = { today }

        var geocoder = CensusGeocoder()
        geocoder.session = session
        geocoder.retryPauses = retryPauses
        geocoder.backupDelay = .milliseconds(20)

        var committee = CommitteeService();            committee.session = session
        var contact = MemberContactService();          contact.session = session
        var finance = OpenFECService();                finance.session = session
        var disclosure = FinancialDisclosureService(); disclosure.session = session
        var market = MarketPerformanceService();       market.session = session

        return RepresentativesStore(
            service: congress,
            geocoder: geocoder,
            bundledDistrict: bundledDistrict,
            stateResolver: resolver,
            committeeService: committee,
            contactService: contact,
            financeService: finance,
            disclosureService: disclosure,
            marketService: market,
            defaults: Self.defaults
        )
    }

    /// In the 119th Congress, after the midterms: the Census Bureau's current
    /// map is already the 120th's.
    static let december2026 = Date(timeIntervalSince1970: 1_797_800_000)
    /// The 120th Congress's first days.
    static let january2027 = Date(timeIntervalSince1970: 1_799_150_000)

    /// Answers the Census Bureau by edition, `nil` meaning the request fails,
    /// and Congress.gov's rosters by Congress. Everything else gets `{}`.
    /// `census` speaks the geocoder's format; TIGERweb's answers are made from
    /// the same body unless `tigerweb` is false, which takes it down.
    private func installRoutes(
        tigerweb: Bool = true,
        census: @escaping @Sendable (_ vintage: String) -> String?,
        roster: @escaping @Sendable (_ congress: Int) -> String
    ) {
        StubURLProtocol.handler = { request in
            guard let url = request.url else { return (200, Data("{}".utf8)) }
            if url.host == "tigerweb.geo.census.gov" {
                let service = url.pathComponents.first { $0.hasPrefix("tigerWMS_") } ?? ""
                let vintage = service.replacingOccurrences(of: "tigerWMS_", with: "") + "_Current"
                guard tigerweb, let body = census(vintage) else { throw URLError(.timedOut) }
                return (200, try Self.tigerwebAnswer(isQuery: url.lastPathComponent == "query", from: body))
            }
            if url.host == "geocoding.geo.census.gov" {
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                let vintage = items?.first { $0.name == "vintage" }?.value ?? ""
                guard let body = census(vintage) else { throw URLError(.timedOut) }
                return (200, Data(body.utf8))
            }
            if url.host == "api.congress.gov", url.path.contains("/member/congress/") {
                return (200, Data(roster(Int(url.pathComponents[4]) ?? 0).utf8))
            }
            return (200, Data("{}".utf8))
        }
    }

    /// The layer list or the query result TIGERweb would give for a geocoder body.
    private static func tigerwebAnswer(isQuery: Bool, from body: String) throws -> Data {
        let root = try JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any]
        let layers = (root?["result"] as? [String: Any])?["geographies"] as? [String: [[String: Any]]] ?? [:]
        let answer: [String: Any] = isQuery
            ? ["features": (layers.first?.value ?? []).map { ["attributes": $0] }]
            : ["layers": layers.keys.flatMap { [["id": 55, "name": "\($0) Labels"], ["id": 54, "name": $0]] }]
        return try JSONSerialization.data(withJSONObject: answer)
    }

    private func layer(_ congress: Int, _ district: Int) -> String {
        """
        {"result":{"geographies":{"\(congress)th Congressional Districts":
          [{"BASENAME":"\(district)","NAME":"Congressional District \(district)"}]}}}
        """
    }

    private struct FixedStateResolver: CoordinateStateResolver {
        let resolved: String?
        func stateCode(at coordinate: CLLocationCoordinate2D) async throws -> String? { resolved }
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        func next() -> Int { lock.withLock { value += 1; return value } }
    }

    private final class TogglableStateResolver: CoordinateStateResolver, @unchecked Sendable {
        let resolved: String?
        var shouldFail = false
        init(resolved: String?) { self.resolved = resolved }
        func stateCode(at coordinate: CLLocationCoordinate2D) async throws -> String? {
            if shouldFail { throw URLError(.notConnectedToInternet) }
            return resolved
        }
    }

    // MARK: - Tests

    @Test @MainActor
    func resolvesStateThenDistrictThenSeatsTheMatchingDelegation() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        installRoutes(roster: californiaRoster, census: districtLayer(7))
        defer { tearDown() }

        let store = makeStore(apiKey: "test-key", resolver: FixedStateResolver(resolved: "CA"))
        await store.loadDelegation(at: coordinate)

        #expect(store.loadState == .ready)
        #expect(store.statusMessage == nil)
        #expect(store.representatives.count == 3)
        #expect(store.representatives.prefix(2).allSatisfy { $0.office == .senator })
        #expect(store.representatives.last?.office == .representative)
        #expect(store.representatives.last?.district == 7)
        #expect(store.cachedCoordinate != nil)
    }

    @Test @MainActor
    func aGeocoderMissLeavesTheHouseMemberOutAndSaysSo() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        installRoutes(roster: californiaRoster, census: noDistrictLayer)
        defer { tearDown() }

        let store = makeStore(apiKey: "test-key", resolver: FixedStateResolver(resolved: "CA"))
        await store.loadDelegation(at: coordinate)

        #expect(store.loadState == .ready)
        #expect(store.statusMessage == nil)
        #expect(store.representatives.count == 2)
        #expect(store.representatives.allSatisfy { $0.office == .senator })
        #expect(store.missingHouseMember == .districtUnknown)
    }

    /// The bug this suite exists for: after the midterms the Census Bureau
    /// answers with next Congress's districts, and this address moved from 11
    /// to 3. The member who represents it until January is still 11's.
    @Test @MainActor
    func theDistrictComesFromTheSittingCongresssMapNotTheNextOne() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        let (next, sitting, roster) = (layer(120, 3), layer(119, 11), californiaRoster)
        installRoutes(census: { $0 == "ACS2025_Current" ? sitting : next }, roster: { _ in roster })
        defer { tearDown() }

        let store = makeStore()
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.last?.district == 11)
        #expect(store.missingHouseMember == nil)
    }

    @Test @MainActor
    func theNewCongressTakesOverOnceItsMembersAreListed() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        let (next, sitting, roster) = (layer(120, 3), layer(119, 11), californiaRoster)
        defer { tearDown() }

        // January 5, but Congress.gov has nobody under the 120th yet.
        installRoutes(census: { $0 == "ACS2025_Current" ? sitting : next },
                      roster: { $0 == 119 ? roster : #"{"members":[]}"# })
        let store = makeStore(on: Self.january2027)
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.last?.district == 11)

        // The same phone, once it does.
        installRoutes(census: { $0 == "ACS2025_Current" ? sitting : next }, roster: { _ in roster })
        await store.loadDelegation(at: coordinate, silent: true)
        #expect(store.representatives.last?.district == 3)
    }

    @Test @MainActor
    func aFailedLookupKeepsTheKnownHouseMemberAndIsRetried() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        let (sitting, roster) = (layer(119, 7), californiaRoster)
        defer { tearDown() }

        // The first request for each map is dropped; the retry answers.
        let attempts = Counter()
        installRoutes(census: { _ in attempts.next() <= 2 ? nil : sitting }, roster: { _ in roster })
        let store = makeStore()
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.last?.district == 7)

        // Then the geocoder goes down. Same place, same Congress: still 7,
        // in the background, on a full reload, and after a relaunch.
        installRoutes(census: { _ in nil }, roster: { _ in roster })
        await store.loadDelegation(at: coordinate, silent: true)
        #expect(store.representatives.last?.district == 7)
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.last?.district == 7)
        let relaunched = makeStore()
        await relaunched.refreshUsingCachedLocation()
        #expect(relaunched.representatives.last?.district == 7)

        // Somewhere else, there's nothing to go on.
        await store.loadDelegation(at: CLLocationCoordinate2D(latitude: 34, longitude: -118))
        #expect(store.missingHouseMember == .districtUnknown)
    }

    /// With the geocoder down, the senators appear without waiting for it, the
    /// gap says a lookup is under way, and then that it failed.
    @Test @MainActor
    func aSlowLookupDoesNotHoldTheSenatorsBack() async throws {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        let roster = californiaRoster
        installRoutes(census: { _ in nil }, roster: { _ in roster })
        defer { tearDown() }

        let store = makeStore(retryPauses: [.seconds(4)])
        let load = Task { await store.loadDelegation(at: coordinate) }
        while store.representatives.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        #expect(store.representatives.count == 2)
        #expect(store.loadState == .ready)
        #expect(store.missingHouseMember == .lookingUp)
        await load.value
        #expect(store.missingHouseMember == .districtUnknown)
    }

    /// The lines in the app answer without the Census Bureau, for the Congress
    /// the roster is from.
    @Test @MainActor
    func theBundledLinesAnswerWithoutTheCensusBureau() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        let roster = californiaRoster
        installRoutes(census: { _ in nil }, roster: { _ in roster })
        defer { tearDown() }

        let store = makeStore(bundledDistrict: { _, state, congress in state == "CA" && congress == 119 ? 11 : nil })
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.last?.district == 11)
        #expect(store.missingHouseMember == nil)
    }

    @Test @MainActor
    func aStateWithOneSeatNeedsNoLookup() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        installRoutes(census: { _ in nil }, roster: { _ in """
            {"members":[{"bioguideId":"B001323","name":"Begich, Nicholas J.","partyName":"Republican","state":"Alaska",
             "district":0,"depiction":null,"terms":{"item":[{"chamber":"House of Representatives","startYear":2025}]}}]}
            """ })
        defer { tearDown() }

        let store = makeStore(resolver: FixedStateResolver(resolved: "AK"))
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.map(\.bioguideID) == ["B001323"])
        #expect(store.missingHouseMember == nil)
    }

    /// A region code abroad is often a state's too: Western Australia is "WA".
    @Test func onlyPlacesInTheUnitedStatesHaveAState() throws {
        #expect(try CoreLocationStateResolver.stateCode(isoCountryCode: "US", administrativeArea: "CA") == "CA")
        #expect(try CoreLocationStateResolver.stateCode(isoCountryCode: "PR", administrativeArea: nil) == "PR")
        #expect(try CoreLocationStateResolver.stateCode(isoCountryCode: nil, administrativeArea: "WA") == nil)
        for (country, region) in [("AU", "WA"), ("BR", "PA"), ("IT", "MI"), ("DE", "BE")] {
            #expect(throws: StateResolutionError.outsideUnitedStates) {
                try CoreLocationStateResolver.stateCode(isoCountryCode: country, administrativeArea: region)
            }
        }
    }

    /// Abroad, the list explains itself and offers the ZIP field. Sample data
    /// would pass for somebody's representatives, so not even DEBUG shows it.
    @Test @MainActor
    func aLocationAbroadShowsNobodyAndSaysWhy() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        installRoutes(roster: californiaRoster, census: districtLayer(7))
        defer { tearDown() }

        let store = makeStore(resolver: AbroadResolver())
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.isEmpty)
        #expect(store.governor == nil)
        #expect(store.loadState == .ready)
        #expect(store.statusMessage == StateResolutionError.outsideUnitedStates.localizedDescription)
    }

    private struct AbroadResolver: CoordinateStateResolver {
        func stateCode(at coordinate: CLLocationCoordinate2D) async throws -> String? {
            throw StateResolutionError.outsideUnitedStates
        }
    }

    @Test @MainActor
    func aDistrictWithNobodyListedIsReportedAsSuch() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        let (sitting, roster) = (layer(119, 52), californiaRoster)
        installRoutes(census: { _ in sitting }, roster: { _ in roster })
        defer { tearDown() }

        let store = makeStore()
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.count == 2)
        #expect(store.missingHouseMember == .noMemberListed)
    }

    // MARK: - Census layer parsing

    @Test func theGeocoderReadsTheCongressAndAtLargeSeats() async throws {
        defer { tearDown() }
        var geocoder = CensusGeocoder()
        geocoder.session = StubURLProtocol.makeSession()
        let wyoming = #"{"result":{"geographies":{"119th Congressional Districts":[{"BASENAME":"Congressional District (at Large)","NAME":"Congressional District (at Large)"}]}}}"#
        let next = layer(120, 10)
        installRoutes(census: { $0 == "ACS2025_Current" ? wyoming : next }, roster: { _ in "{}" })
        #expect(try await geocoder.congressionalDistrict(at: coordinate, congress: 119) == 0)
        #expect(try await geocoder.congressionalDistrict(at: coordinate, congress: 120) == 10)
        #expect(try await geocoder.congressionalDistrict(at: coordinate, congress: 121) == nil)
    }

    @Test func theGeocoderStepsInWhenTIGERwebIsDown() async throws {
        defer { tearDown() }
        var geocoder = CensusGeocoder()
        geocoder.session = StubURLProtocol.makeSession()
        geocoder.retryPauses = []
        let (next, sitting) = (layer(120, 10), layer(119, 37))
        installRoutes(tigerweb: false, census: { $0 == "ACS2025_Current" ? sitting : next }, roster: { _ in "{}" })
        #expect(try await geocoder.congressionalDistrict(at: coordinate, congress: 119) == 37)
        #expect(try await geocoder.congressionalDistrict(at: coordinate, congress: 120) == 10)
    }

    /// A stalled TIGERweb doesn't hold the geocoder's answer back.
    @Test func theGeocoderDoesNotWaitForAStalledTIGERweb() async throws {
        defer { tearDown() }
        var geocoder = CensusGeocoder()
        geocoder.session = StubURLProtocol.makeSession()
        geocoder.retryPauses = [.seconds(30)]
        geocoder.backupDelay = .milliseconds(20)
        let sitting = layer(119, 37)
        installRoutes(tigerweb: false, census: { _ in sitting }, roster: { _ in "{}" })
        let start = ContinuousClock.now
        #expect(try await geocoder.congressionalDistrict(at: coordinate, congress: 119) == 37)
        #expect(ContinuousClock.now - start < .seconds(10))
    }

    // MARK: - House votes

    /// The House takes more than one page of votes a year and the newest aren't
    /// on the first, so a member's record has to be read to the last page. In a
    /// new Congress's first weeks the previous one's votes fill it out.
    @Test(arguments: [(december2026, ["119-HR-900"]), (january2027, ["120-HR-5", "119-HR-900"])])
    func votingHistoryReachesTheNewestVotes(today: Date, expected: [String]) async {
        defer { tearDown() }
        StubURLProtocol.handler = { request in
            let url = request.url!
            let parts = url.path.split(separator: "/").map(String.init)   // v3, house-vote, congress, session, …
            func json(_ text: String) -> (Int, Data) { (200, Data(text.utf8)) }
            guard parts.count >= 3 else { return json("{}") }
            if parts[1] == "bill" { return json(#"{"bill":{"title":"An Act"}}"#) }
            guard parts[1] == "house-vote" else { return json("{}") }
            let (congress, session) = (parts[2], parts[3])
            if parts.count == 4 {
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                let offset = Int(query?.first { $0.name == "offset" }?.value ?? "0") ?? 0
                func row(_ number: Int, _ date: String) -> String {
                    #"{"rollCallNumber":\#(number),"sessionNumber":\#(session),"startDate":"\#(date)T12:00:00-05:00"}"#
                }
                let rows: [String] = switch (congress, session, offset) {
                case ("119", "2", 0): (1...250).map { row($0, "2026-03-01") }
                case ("119", "2", 250): [row(900, "2026-12-17")]
                case ("120", "1", 0): [row(5, "2027-01-04")]
                default: []
                }
                return json(#"{"houseRollCallVotes":[\#(rows.joined(separator: ","))]}"#)
            }
            let number = parts[4]
            if parts.count == 6 {
                return json(#"{"houseRollCallVoteMemberVotes":{"results":[{"bioguideID":"H007","voteCast":"Yea"}]}}"#)
            }
            let question = (Int(number) ?? 0) > 250 || congress == "120" ? "On Passage" : "On the Motion to Table"
            return json(#"{"houseRollCallVote":{"rollCallNumber":\#(number),"sessionNumber":\#(session),"startDate":"2026-12-17T12:00:00-05:00","voteQuestion":"\#(question)","legislationType":"HR","legislationNumber":"\#(number)"}}"#)
        }
        var service = CongressService()
        service.apiKey = "test-key"
        service.session = StubURLProtocol.makeSession()
        service.today = { today }
        let member = Representative(name: "Ami Bera", party: .democrat, office: .representative, state: "California",
                                    district: 7, bioguideID: "H007", officeLatitude: 0, officeLongitude: 0)
        let votes = await service.votingHistory(for: member)
        let keys = votes.map { "\($0.congress ?? 0)-\($0.type ?? "")-\($0.number ?? "")" }
        #expect(Set(keys) == Set(expected))
    }

    @Test @MainActor
    func aMissingCongressKeyFallsBackToSampleDataWithANote() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        installRoutes(roster: californiaRoster, census: districtLayer(7))
        defer { tearDown() }

        let store = makeStore(
            apiKey: CongressService.apiKeyPlaceholder,
            resolver: FixedStateResolver(resolved: "CA")
        )
        await store.loadDelegation(at: coordinate)

        #expect(store.loadState == .ready)
        #expect(store.statusMessage?.contains("API key") == true)
        // DEBUG builds show bundled sample data rather than an empty grid.
        #expect(!store.representatives.isEmpty)
    }

    @Test @MainActor
    func aStateFailureSurfacesAMessageButASilentRefreshKeepsTheCachedDelegation() async {
        Self.defaults.removeObject(forKey: "cachedDelegation")
        installRoutes(roster: californiaRoster, census: districtLayer(7))
        defer { tearDown() }

        let resolver = TogglableStateResolver(resolved: "CA")
        let store = makeStore(apiKey: "test-key", resolver: resolver)

        // A first, working load establishes a real delegation.
        await store.loadDelegation(at: coordinate)
        #expect(store.representatives.count == 3)
        let seated = Set(store.representatives.compactMap(\.bioguideID))

        // A background refresh whose state lookup fails must not disturb it.
        resolver.shouldFail = true
        await store.loadDelegation(at: coordinate, silent: true)
        #expect(Set(store.representatives.compactMap(\.bioguideID)) == seated)
        #expect(store.statusMessage == nil)
        #expect(store.loadState == .ready)

        // A visible retry that still fails surfaces the error instead.
        await store.loadDelegation(at: coordinate)
        #expect(store.statusMessage != nil)
        #expect(store.loadState == .ready)
    }
}
