//
//  LegiScanServicesTests.swift
//  EagleEyeTests
//
//  End-to-end coverage for everything that reads LegiScan — `LegiScanService`
//  (governors' "Laws Passed" + the state bill feed), `StateLegislatorService`
//  (state rosters) and `StateBillsStore` — driven from fixtures shaped like the
//  live API (modeled on Oregon's and Texas's 2026-09 responses):
//
//    • the mixed-in `"session"` entry, unknown status codes, and rows missing a
//      title/date are dropped; `status` decodes as either an Int or a String;
//    • `signedLaws` keeps only status 4, newest first, capped by `limit`;
//      `masterList` keeps every known status, newest first;
//    • LegiScan's HTTP-200 `"status": "ERROR"` body throws instead of reading as
//      an empty state, and its alert text (which echoes the API key) is
//      sanitized; non-2xx and a missing key throw their own errors;
//    • rosters trust the "SD-"/"HD-" district code over a stale `role_id`,
//      skip committee pseudo-members, and sort by name;
//    • the current session is picked deterministically — latest year, open
//      over adjourned, then highest `session_id`;
//    • `StateBillsStore` maps a missing key to `.notConfigured`, anything else
//      to `.requestFailed`, and clears its bills on failure.
//
//  Uses its own `URLProtocol` rather than the shared `StubURLProtocol`: that
//  one's handler is process-wide, and Swift Testing runs separate suites in
//  parallel, so two suites sharing it would answer each other's requests.
//

import Testing
import Foundation
@testable import Politica

private final class LegiScanStubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LegiScanStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let (status, body) = Self.handler?(request) ?? (500, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct LegiScanServicesTests {

    // MARK: - Fixtures

    private static let masterList = """
    {"status":"OK","masterlist":{
      "session":{"session_id":2252,"state_id":37,"year_start":2026,"session_name":"2026 Legislative Measures"},
      "0":{"bill_id":1,"number":"HB4001","url":"https://legiscan.com/OR/bill/HB4001/2026","status_date":"2026-03-06","status":6,"title":"Relating to immigration.","description":"Directs a study."},
      "1":{"bill_id":2,"number":"SB1502","url":"https://legiscan.com/OR/bill/SB1502/2026","status_date":"2026-04-14","status":4,"title":"Relating to measures.","description":"  "},
      "2":{"bill_id":3,"number":"SB1575","url":"https://legiscan.com/OR/bill/SB1575/2026","status_date":"2026-04-07","status":"4","title":"Relating to hospice licensure.","description":"Updates licensure."},
      "3":{"bill_id":4,"number":"HB4100","status_date":"2026-02-02","status":1,"title":"Relating to parks.","description":"Parks."},
      "4":{"bill_id":5,"number":"HB4200","status_date":"2026-02-03","status":9,"title":"Unknown status code.","description":"x"},
      "5":{"bill_id":6,"number":"HB4300","status_date":"2026-02-04","status":2,"title":"","description":"No title."},
      "6":{"bill_id":7,"number":"HB4400","status_date":"not-a-date","status":4,"title":"Bad date.","description":"x"}
    }}
    """

    private static let apiError = """
    {"status":"ERROR","alert":{"message":"Invalid API key format -- 172.56.155.58 -- /?key=SECRETKEY123&op=getMasterList&state=OR"}}
    """

    private static let sessionList = """
    {"status":"OK","sessions":[
      {"session_id":2223,"year_start":2025,"sine_die":1,"special":1,"session_name":"2nd Special Session"},
      {"session_id":2221,"year_start":2025,"sine_die":1,"special":1,"session_name":"1st Special Session"},
      {"session_id":2160,"year_start":2025,"sine_die":1,"special":0,"session_name":"Regular Session"},
      {"session_id":2108,"year_start":2023,"sine_die":0,"special":1,"session_name":"Old but open"}
    ]}
    """

    private static let sessionPeople = """
    {"status":"OK","sessionpeople":{"session":{"session_id":2223},"people":[
      {"people_id":1,"party":"D","role_id":2,"name":"Sara Gelser Blouin","district":"SD-008"},
      {"people_id":2,"party":"R","role_id":1,"name":"Christine Drazan","district":"SD-026"},
      {"people_id":3,"party":"R","role_id":1,"name":"Bobby Levy","district":"HD-058"},
      {"people_id":4,"party":"I","role_id":2,"name":"Odd Code","district":"LD-03"},
      {"people_id":5,"party":"","role_id":1,"name":"Rules","district":""},
      {"people_id":6,"party":"D","role_id":3,"name":"Ways and Means","district":""}
    ]}}
    """

    private func respond(_ handler: @escaping (URLRequest) -> (Int, String)) {
        LegiScanStubProtocol.handler = { request in
            let (status, body) = handler(request)
            return (status, Data(body.utf8))
        }
    }

    private func operation(of request: URLRequest) -> String? {
        URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "op" }?.value
    }

    private var lawService: LegiScanService {
        LegiScanService(apiKey: "test-key", session: LegiScanStubProtocol.makeSession())
    }

    private var rosterService: StateLegislatorService {
        StateLegislatorService(apiKey: "test-key", session: LegiScanStubProtocol.makeSession())
    }

    // MARK: - LegiScanService

    @Test func signedLawsKeepsOnlyPassedBillsNewestFirst() async throws {
        respond { _ in (200, Self.masterList) }
        let laws = try await lawService.signedLaws(forState: "OR")

        #expect(laws.map(\.title) == ["Relating to measures. — SB1502", "Relating to hospice licensure. — SB1575"])
        // A blank description falls back to the title; a real one is kept.
        #expect(laws[0].summary == "Relating to measures.")
        #expect(laws[1].summary == "Updates licensure.")
        #expect(laws[0].sourceURL?.absoluteString == "https://legiscan.com/OR/bill/SB1502/2026")
        #expect(laws.allSatisfy { $0.state == "OR" })
    }

    @Test func signedLawsHonorsTheLimit() async throws {
        respond { _ in (200, Self.masterList) }
        let laws = try await lawService.signedLaws(forState: "OR", limit: 1)
        #expect(laws.map(\.title) == ["Relating to measures. — SB1502"])
    }

    @Test func masterListKeepsEveryKnownStatusAndDropsUnusableRows() async throws {
        respond { _ in (200, Self.masterList) }
        let bills = try await lawService.masterList(forState: "OR")

        // Dropped: the "session" entry, status 9, the untitled row, the bad date.
        #expect(bills.map(\.title) == [
            "Relating to measures. — SB1502",
            "Relating to hospice licensure. — SB1575",
            "Relating to immigration. — HB4001",
            "Relating to parks. — HB4100",
        ])
        #expect(bills.map(\.status) == [.passed, .passed, .failed, .introduced])
    }

    @Test func requestCarriesKeyOperationAndState() async throws {
        nonisolated(unsafe) var seen: [URLQueryItem] = []
        LegiScanStubProtocol.handler = { request in
            seen = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            return (200, Data(Self.masterList.utf8))
        }
        _ = try await lawService.masterList(forState: "OR")
        #expect(seen.contains(URLQueryItem(name: "key", value: "test-key")))
        #expect(seen.contains(URLQueryItem(name: "op", value: "getMasterList")))
        #expect(seen.contains(URLQueryItem(name: "state", value: "OR")))
    }

    @Test func apiLevelErrorThrowsInsteadOfReadingAsEmpty() async {
        respond { _ in (200, Self.apiError) }
        await #expect(throws: LegiScanService.ServiceError.self) {
            _ = try await lawService.signedLaws(forState: "OR")
        }
        do {
            _ = try await lawService.masterList(forState: "OR")
            Issue.record("expected an apiError")
        } catch LegiScanService.ServiceError.apiError(let message) {
            #expect(message == "Invalid API key format")
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    @Test func alertTextNeverLeaksTheKeyOrIP() {
        let raw = "Invalid API key format -- 172.56.155.58 -- /?key=SECRETKEY123&op=getMasterList"
        let cleaned = LegiScanService.sanitized(raw)
        #expect(cleaned == "Invalid API key format")
        #expect(!cleaned.contains("SECRETKEY123") && !cleaned.contains("172.56"))
        #expect(LegiScanService.sanitized(nil) == "Unknown error")
        #expect(LegiScanService.sanitized("  ") == "Unknown error")
    }

    @Test func nonSuccessStatusThrowsBadResponse() async {
        respond { _ in (503, "") }
        do {
            _ = try await lawService.masterList(forState: "OR")
            Issue.record("expected badResponse")
        } catch LegiScanService.ServiceError.badResponse(let code) {
            #expect(code == 503)
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    @Test func missingKeyThrowsBeforeAnyRequest() async {
        nonisolated(unsafe) var requested = false
        LegiScanStubProtocol.handler = { _ in requested = true; return (200, Data()) }
        for key in ["", LegiScanService.apiKeyPlaceholder] {
            let service = LegiScanService(apiKey: key, session: LegiScanStubProtocol.makeSession())
            do {
                _ = try await service.signedLaws(forState: "OR")
                Issue.record("expected missingAPIKey")
            } catch LegiScanService.ServiceError.missingAPIKey {
            } catch {
                Issue.record("unexpected error \(error)")
            }
        }
        #expect(!requested)
    }

    // MARK: - StateLegislatorService

    @Test func rosterTrustsTheDistrictCodeOverAStaleRoleID() async throws {
        nonisolated(unsafe) var requestedSession: String?
        LegiScanStubProtocol.handler = { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if items.contains(URLQueryItem(name: "op", value: "getSessionList")) {
                return (200, Data(Self.sessionList.utf8))
            }
            requestedSession = items.first { $0.name == "id" }?.value
            return (200, Data(Self.sessionPeople.utf8))
        }
        let roster = try await rosterService.legislators(forState: "OR")

        // Latest year wins over an older open session; among the three 2025
        // sessions (all adjourned) the highest ID — the newest — is used.
        #expect(requestedSession == "2223")

        // Committee pseudo-members (no district) are gone; sorted by name.
        #expect(roster.map(\.name) == ["Bobby Levy", "Christine Drazan", "Odd Code", "Sara Gelser Blouin"])

        let chambers = Dictionary(uniqueKeysWithValues: roster.map { ($0.name, $0.chamber) })
        #expect(chambers["Christine Drazan"] == .upper)      // role_id 1, but SD-026
        #expect(chambers["Sara Gelser Blouin"] == .upper)
        #expect(chambers["Bobby Levy"] == .lower)
        #expect(chambers["Odd Code"] == .upper)              // no HD/SD prefix → role_id 2

        let parties = Dictionary(uniqueKeysWithValues: roster.map { ($0.name, $0.party) })
        #expect(parties["Bobby Levy"] == .republican)
        #expect(parties["Odd Code"] == .independent)
    }

    @Test func stateWithNoSessionsThrowsNoSessionFound() async {
        respond { _ in (200, #"{"status":"OK","sessions":[]}"#) }
        do {
            _ = try await rosterService.legislators(forState: "ZZ")
            Issue.record("expected noSessionFound")
        } catch StateLegislatorService.ServiceError.noSessionFound {
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    @Test func rosterAPIErrorThrowsRatherThanReturningAnEmptyRoster() async {
        respond { _ in (200, Self.apiError) }
        await #expect(throws: (any Error).self) {
            _ = try await rosterService.legislators(forState: "OR")
        }
    }

    // MARK: - StateBillsStore

    @MainActor
    @Test func storePublishesBillsThenClassifiesFailures() async {
        respond { _ in (200, Self.masterList) }
        let store = StateBillsStore(service: lawService)
        await store.load(forState: "OR")
        #expect(store.bills.count == 4)
        #expect(store.loadFailure == nil)
        #expect(!store.isLoading)

        // A later failure clears the list and says why.
        respond { _ in (200, Self.apiError) }
        await store.load(forState: "OR")
        #expect(store.bills.isEmpty)
        #expect(store.loadFailure == .requestFailed)

        let unconfigured = StateBillsStore(service: LegiScanService(apiKey: "", session: LegiScanStubProtocol.makeSession()))
        await unconfigured.load(forState: "OR")
        #expect(unconfigured.bills.isEmpty)
        #expect(unconfigured.loadFailure == .notConfigured)
    }
}
