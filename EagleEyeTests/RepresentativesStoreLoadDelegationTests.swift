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
//  `.serialized` because `StubURLProtocol.handler` and the delegation cache in
//  `UserDefaults` are process-wide.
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

    /// Routes every stubbed request: the Congress.gov roster, the Census
    /// geocoder, and a benign `{}` for every enrichment call so those degrade to
    /// "no data" without touching the network.
    private func installRoutes(roster: String, census: String) {
        StubURLProtocol.handler = { request in
            guard let url = request.url else { return (200, Data("{}".utf8)) }
            if url.host == "api.congress.gov", url.path.contains("/member/congress/") {
                return (200, Data(roster.utf8))
            }
            if url.host?.contains("geocoding.geo.census.gov") == true {
                return (200, Data(census.utf8))
            }
            return (200, Data("{}".utf8))
        }
    }

    private func tearDown() {
        StubURLProtocol.handler = nil
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
    }

    @MainActor
    private func makeStore(apiKey: String, resolver: CoordinateStateResolver) -> RepresentativesStore {
        let session = StubURLProtocol.makeSession()

        var congress = CongressService()
        congress.apiKey = apiKey
        congress.session = session
        congress.senateService.session = session

        var geocoder = CensusGeocoder()
        geocoder.session = session

        var committee = CommitteeService();            committee.session = session
        var contact = MemberContactService();          contact.session = session
        var finance = OpenFECService();                finance.session = session
        var disclosure = FinancialDisclosureService(); disclosure.session = session
        var market = MarketPerformanceService();       market.session = session

        return RepresentativesStore(
            service: congress,
            geocoder: geocoder,
            stateResolver: resolver,
            committeeService: committee,
            contactService: contact,
            financeService: finance,
            disclosureService: disclosure,
            marketService: market
        )
    }

    private struct FixedStateResolver: CoordinateStateResolver {
        let resolved: String?
        func stateCode(at coordinate: CLLocationCoordinate2D) async throws -> String? { resolved }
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
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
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
    func aGeocoderMissStillSeatsTheLowestNumberedHouseMember() async {
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
        installRoutes(roster: californiaRoster, census: noDistrictLayer)
        defer { tearDown() }

        let store = makeStore(apiKey: "test-key", resolver: FixedStateResolver(resolved: "CA"))
        await store.loadDelegation(at: coordinate)

        #expect(store.loadState == .ready)
        #expect(store.statusMessage == nil)
        #expect(store.representatives.count == 3)
        // No district resolved -> fall back to the lowest-numbered seat (3).
        #expect(store.representatives.last?.district == 3)
    }

    @Test @MainActor
    func aMissingCongressKeyFallsBackToSampleDataWithANote() async {
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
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
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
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
