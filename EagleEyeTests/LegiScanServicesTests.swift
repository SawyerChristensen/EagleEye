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
//    • `signedLaws` keeps only status-4 bills, newest first, capped by `limit`,
//      dropping resolutions (by number or by an "adopted" last action) and
//      dates still to come; it reads back past a session with no laws yet,
//      skips sessions that ended before its oldest law, and reads a session's
//      master list again only once its `session_hash` changes;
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

    /// `masterList` alone, as Oregon's only session.
    private static let singleSession = """
    {"status":"OK","sessions":[{"session_id":2252,"year_start":2026,"year_end":2026,"session_hash":"h2252"}]}
    """

    /// Oregon's sessions in December 2026, out of order: the 2027 session is
    /// on file with prefiled bills only, ahead of the 2026 and 2025 ones that
    /// hold laws.
    private static let sessionsAfterPrefiling = """
    {"status":"OK","sessions":[
      {"session_id":2160,"year_start":2025,"year_end":2025,"session_hash":"h2160","session_name":"2025 Regular Session"},
      {"session_id":2311,"year_start":2027,"year_end":2027,"session_hash":"h2311","session_name":"2027 Legislative Measures"},
      {"session_id":2252,"year_start":2026,"year_end":2026,"session_hash":"h2252","session_name":"2026 Legislative Measures"}
    ]}
    """

    private static let prefiledOnly = """
    {"status":"OK","masterlist":{
      "session":{"session_id":2311,"year_start":2027},
      "0":{"bill_id":20,"number":"HB2001","status_date":"2026-12-10","status":1,"title":"Prefiled.","description":"x"}
    }}
    """

    private static let session2025 = """
    {"status":"OK","masterlist":{
      "0":{"bill_id":30,"number":"HB3000","status_date":"2025-06-30","status":4,"title":"Relating to bridges.","description":"Bridges.","last_action":"Chapter 400, (2025 Laws)"},
      "1":{"bill_id":31,"number":"SB30","status_date":"2025-05-01","status":4,"title":"Relating to roads.","description":"Roads."}
    }}
    """

    /// A 2026 special session listed first, the 2025–26 regular session it
    /// overlaps, and a 2024 session that ended before either.
    private static let overlappingSessions = """
    {"status":"OK","sessions":[
      {"session_id":2252,"year_start":2026,"year_end":2026,"session_hash":"a"},
      {"session_id":2160,"year_start":2025,"year_end":2026,"session_hash":"b"},
      {"session_id":2100,"year_start":2024,"year_end":2024,"session_hash":"c"}
    ]}
    """

    private static let regularSession2025to26 = """
    {"status":"OK","masterlist":{
      "0":{"bill_id":40,"number":"HB4","status_date":"2026-05-01","status":4,"title":"Relating to budgets.","description":"Budget."}
    }}
    """

    /// Status-4 items as different states number and describe them (taken
    /// from live 2026 master lists): three laws, then resolutions and a law
    /// whose effective date is still to come.
    private static let mixedEnacted = """
    {"status":"OK","masterlist":{
      "0":{"bill_id":50,"number":"HB10","status_date":"2026-06-01","status":4,"title":"A law.","description":"x","last_action":"Signed by Governor"},
      "1":{"bill_id":51,"number":"SBX11","status_date":"2026-05-01","status":4,"title":"An extraordinary-session law.","description":"x","last_action":"Chaptered by Secretary of State. Chapter 3, Statutes of 2026."},
      "2":{"bill_id":52,"number":"LB1","status_date":"2026-02-25","status":4,"title":"A unicameral law.","description":"x","last_action":"Approved by Governor on February 25, 2026"},
      "3":{"bill_id":53,"number":"HR654","status_date":"2026-06-02","status":4,"title":"Recognizing a day.","description":"x","last_action":"Adopted"},
      "4":{"bill_id":54,"number":"K00010","status_date":"2026-06-03","status":4,"title":"Memorializing the governor.","description":"x","last_action":"adopted"},
      "5":{"bill_id":55,"number":"H3691","status_date":"2026-06-04","status":4,"title":"Archery champions.","description":"x","last_action":"Introduced and adopted"},
      "6":{"bill_id":56,"number":"S7001","status_date":"2026-06-05","status":4,"title":"Senate resolution of condolence.","description":"x","last_action":"Senate read and passed"},
      "7":{"bill_id":57,"number":"H1248","status_date":"2026-06-06","status":4,"title":"An appointment.","description":"x","last_action":"Ch. Res 2026-9"},
      "8":{"bill_id":58,"number":"HB58","status_date":"2999-03-12","status":4,"title":"Takes effect later.","description":"x","last_action":"Effective"}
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

    /// Answers `getSessionList` with `sessions` and `getMasterList` with the
    /// list for the session ID asked for, reporting each ID read in order.
    private func respond(sessions: String, masterLists: [String: String], onRead: @escaping (String) -> Void = { _ in }) {
        LegiScanStubProtocol.handler = { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if items.contains(URLQueryItem(name: "op", value: "getSessionList")) {
                return (200, Data(sessions.utf8))
            }
            let id = items.first { $0.name == "id" }?.value ?? ""
            onRead(id)
            return (200, Data((masterLists[id] ?? #"{"status":"OK","masterlist":{}}"#).utf8))
        }
    }

    private func operation(of request: URLRequest) -> String? {
        URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "op" }?.value
    }

    /// A service with an empty law cache of its own, so no earlier test's
    /// sessions answer for this one's. The suite runs serially, so emptying
    /// the shared test domain here is safe.
    private var lawService: LegiScanService {
        let suite = "LegiScanServicesTests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return LegiScanService(
            apiKey: "test-key",
            session: LegiScanStubProtocol.makeSession(),
            lawCache: LegiScanSessionLawCache(defaults: defaults)
        )
    }

    private var rosterService: StateLegislatorService {
        StateLegislatorService(apiKey: "test-key", session: LegiScanStubProtocol.makeSession())
    }

    // MARK: - LegiScanService

    @Test func signedLawsKeepsOnlyPassedBillsNewestFirst() async throws {
        respond(sessions: Self.singleSession, masterLists: ["2252": Self.masterList])
        let laws = try await lawService.signedLaws(forState: "OR")

        #expect(laws.map(\.title) == ["Relating to measures. — SB1502", "Relating to hospice licensure. — SB1575"])
        // A blank description falls back to the title; a real one is kept.
        #expect(laws[0].summary == "Relating to measures.")
        #expect(laws[1].summary == "Updates licensure.")
        #expect(laws[0].sourceURL?.absoluteString == "https://legiscan.com/OR/bill/SB1502/2026")
        #expect(laws.allSatisfy { $0.state == "OR" })
    }

    @Test func signedLawsHonorsTheLimit() async throws {
        respond(sessions: Self.singleSession, masterLists: ["2252": Self.masterList])
        let laws = try await lawService.signedLaws(forState: "OR", limit: 1)
        #expect(laws.map(\.title) == ["Relating to measures. — SB1502"])
    }

    /// The bug this guards: with only the current session read, a state whose
    /// 2027 session was on file with prefiled bills showed no laws at all.
    @Test func signedLawsReadsBackPastASessionWithNoLawsYet() async throws {
        nonisolated(unsafe) var read: [String] = []
        respond(
            sessions: Self.sessionsAfterPrefiling,
            masterLists: ["2311": Self.prefiledOnly, "2252": Self.masterList, "2160": Self.session2025]
        ) { read.append($0) }
        let laws = try await lawService.signedLaws(forState: "OR")

        #expect(read == ["2311", "2252", "2160"])
        #expect(laws.map(\.title) == [
            "Relating to measures. — SB1502",
            "Relating to hospice licensure. — SB1575",
            "Relating to bridges. — HB3000",
            "Relating to roads. — SB30",
        ])
    }

    @Test func signedLawsReadsAnOverlappingSessionButSkipsOnesThatEndedEarlier() async throws {
        nonisolated(unsafe) var read: [String] = []
        respond(
            sessions: Self.overlappingSessions,
            masterLists: ["2252": Self.masterList, "2160": Self.regularSession2025to26, "2100": Self.session2025]
        ) { read.append($0) }
        let laws = try await lawService.signedLaws(forState: "OR", limit: 2)

        // Two laws from 2026 are in hand after the first session; the regular
        // session ran into 2026 and has a newer one, while 2024's ended first.
        #expect(read == ["2252", "2160"])
        #expect(laws.map(\.title) == ["Relating to budgets. — HB4", "Relating to measures. — SB1502"])
    }

    @Test func signedLawsDropsResolutionsAndDatesStillToCome() async throws {
        respond(
            sessions: #"{"status":"OK","sessions":[{"session_id":9,"year_start":2026,"year_end":2026,"session_hash":"m"}]}"#,
            masterLists: ["9": Self.mixedEnacted]
        )
        let laws = try await lawService.signedLaws(forState: "OR")
        #expect(laws.map(\.title) == [
            "A law. — HB10",
            "An extraordinary-session law. — SBX11",
            "A unicameral law. — LB1",
        ])
    }

    @Test func signedLawsReadsASessionAgainOnlyOnceItsHashChanges() async throws {
        let service = lawService
        let masterLists = ["2311": Self.prefiledOnly, "2252": Self.masterList, "2160": Self.session2025]
        nonisolated(unsafe) var read: [String] = []
        respond(sessions: Self.sessionsAfterPrefiling, masterLists: masterLists) { read.append($0) }

        let first = try await service.signedLaws(forState: "OR")
        let second = try await service.signedLaws(forState: "OR")
        #expect(read == ["2311", "2252", "2160"])
        #expect(second.map(\.title) == first.map(\.title))

        // More bills prefiled for 2027: only that session is read again.
        read = []
        respond(
            sessions: Self.sessionsAfterPrefiling.replacingOccurrences(of: "h2311", with: "h2311-v2"),
            masterLists: masterLists
        ) { read.append($0) }
        _ = try await service.signedLaws(forState: "OR")
        #expect(read == ["2311"])

        // Asking for more laws than were stored reads the sessions again.
        read = []
        _ = try await service.signedLaws(forState: "OR", limit: 30)
        #expect(read == ["2311", "2252", "2160"])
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
