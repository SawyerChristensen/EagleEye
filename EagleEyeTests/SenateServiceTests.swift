//
//  SenateServiceTests.swift
//  EagleEyeTests
//
//  Pins how senators' votes are read from Senate.gov's roll-call XML — the
//  passage votes kept, their order, the previous Congress read in a new one's
//  first weeks, a bill's full roster — and, above all, that a request Senate.gov
//  turns away comes back as a failure rather than as a senator who hasn't
//  voted. Senate.gov's CDN answers some networks with 403 "Access Denied" for
//  every page (see `SenateService`), so that case is the one users abroad see.
//
//  The XML is cut down from Senate.gov's own files (vote_menu_119_2.xml and
//  vote_119_2_00270.xml as archived on 2026-11-26), keeping their quirks: a
//  question with a line break inside it, and two spaces before the time.
//
//  Its own `URLProtocol`, because Swift Testing runs suites in parallel and
//  `StubURLProtocol.handler` is process-wide.
//

import Testing
import Foundation
@testable import Politica

private final class SenateStubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (Int, Data))?

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SenateStubProtocol.self]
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
                url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil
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

/// Records every address requested, to check which Congresses were read.
private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [String] = []
    func add(_ path: String) { lock.withLock { paths.append(path) } }
    var all: [String] { lock.withLock { paths } }
}

@Suite(.serialized)
struct SenateServiceTests {

    // MARK: - Fixtures

    /// In the 119th Congress, after the midterms.
    static let december2026 = Date(timeIntervalSince1970: 1_797_800_000)
    /// The 120th Congress's first days, when the 119th is still read too.
    static let january2027 = Date(timeIntervalSince1970: 1_799_150_000)

    private static let accessDenied = Data("""
    <HTML><HEAD>
    <TITLE>Access Denied</TITLE>
    </HEAD><BODY>
    <H1>Access Denied</H1>
    You don't have permission to access "http&#58;&#47;&#47;www&#46;senate&#46;gov&#47;&#36;&#40;SERVE&#95;403&#41;&#47;legislative&#47;LIS&#47;roll&#95;call&#95;lists&#47;vote&#95;menu&#95;119&#95;2&#46;xml&#63;" on this server.<P>
    </BODY>
    </HTML>
    """.utf8)

    private static func menuVote(_ number: String, _ issue: String, _ question: String, _ title: String) -> String {
        """
            <vote>
              <vote_number>\(number)</vote_number>
              <vote_date>19-Nov</vote_date>
              <issue>\(issue)</issue>
              <question>\(question)
                 </question>
              <result>Passed</result>
              <vote_tally>
                <yeas>62</yeas>
                <nays>33</nays>
              </vote_tally>
              <title>\(title)</title>
            </vote>
        """
    }

    private static func menu(congress: Int, session: Int, _ votes: [String]) -> Data {
        Data("""
        <?xml version="1.0" encoding="UTF-8"?><vote_summary>
          <congress>\(congress)</congress>
          <session>\(session)</session>
          <congress_year>2026</congress_year>
          <votes>
        \(votes.joined(separator: "\n"))
          </votes>
        </vote_summary>
        """.utf8)
    }

    /// The 119th Congress's second session: two passage votes and a concurrent
    /// resolution among a cloture vote on a nomination, a motion to table and a
    /// nomination's confirmation.
    private static let menu119Session2 = menu(congress: 119, session: 2, [
        menuVote("00279", "PN1272-10", "On the Cloture Motion", "Motion to Invoke Cloture: Jesus A. Osete to be U.S. District Judge"),
        menuVote("00270", "H.R. 2347", "On Passage of the Bill", "H.R. 2347, as Amended; A bill to amend the Internal Revenue Code of 1986"),
        menuVote("00269", "H.Con.Res. 93", "On the Concurrent Resolution", "H.Con.Res. 93; A concurrent resolution directing the President"),
        menuVote("00266", "S.Amdt. 3902", "On the Motion to Table", "Motion to Table Amendment No. 3902"),
        menuVote("00250", "S. 4668", "On Passage of the Bill", "S. 4668, as amended; A bill to protect the name, image, and likeness rights"),
        menuVote("00248", "PN511", "On the Nomination", "Confirmation: A nominee"),
    ])

    private static let menu119Session1 = menu(congress: 119, session: 1, [
        menuVote("00659", "H.R. 4", "On Passage of the Bill", "H.R. 4; Rescissions Act of 2025"),
        menuVote("00658", "PN100", "On the Cloture Motion", "Motion to Invoke Cloture: A nominee"),
    ])

    private static let menu120Session1 = menu(congress: 120, session: 1, [
        menuVote("00002", "S. 5", "On Passage of the Bill", "S. 5; A bill"),
        menuVote("00001", "S.Res. 1", "On the Resolution", "S.Res. 1; A resolution informing the House"),
    ])

    private static func member(_ first: String, _ last: String, _ party: String, _ state: String, _ cast: String, _ lis: String) -> String {
        """
            <member>
              <member_full>\(last) (\(party)-\(state))</member_full>
              <last_name>\(last)</last_name>
              <first_name>\(first)</first_name>
              <party>\(party)</party>
              <state>\(state)</state>
              <vote_cast>\(cast)</vote_cast>
              <lis_member_id>\(lis)</lis_member_id>
            </member>
        """
    }

    /// One roll call's detail file. `padillaCast` is how California's senior
    /// senator voted; Schiff always votes the other way, and Wyden abstains.
    private static func detail(congress: Int, session: Int, number: Int, measure: String, padillaCast: String, date: String = "November 19, 2026,  09:30 PM") -> Data {
        let schiffCast = padillaCast == "Yea" ? "Nay" : "Yea"
        return Data("""
        <?xml version="1.0" encoding="UTF-8"?><roll_call_vote>
          <congress>\(congress)</congress>
          <session>\(session)</session>
          <congress_year>2026</congress_year>
          <vote_number>\(number)</vote_number>
          <vote_date>\(date)</vote_date>
          <modify_date>November 20, 2026,  11:33 AM</modify_date>
          <vote_question_text>On Passage of the Bill \(measure)</vote_question_text>
          <vote_document_text>A bill to amend the Internal Revenue Code of 1986.</vote_document_text>
          <vote_result_text>Bill Passed (62-33)</vote_result_text>
          <question>On Passage of the Bill</question>
          <vote_title>\(measure), as Amended</vote_title>
          <majority_requirement>1/2</majority_requirement>
          <vote_result>Bill Passed</vote_result>
          <document>
            <document_congress>\(congress)</document_congress>
            <document_type>H.R.</document_type>
            <document_number>2347</document_number>
            <document_name>\(measure)</document_name>
            <document_title>A bill to amend the Internal Revenue Code of 1986 to exclude certain damages from gross income.</document_title>
            <document_short_title>Survivors Tax Relief Act</document_short_title>
          </document>
          <count>
            <yeas>62</yeas>
            <nays>33</nays>
            <present/>
            <absent>5</absent>
          </count>
          <members>
        \(member("Alex", "Padilla", "D", "CA", padillaCast, "S413"))
        \(member("Adam", "Schiff", "D", "CA", schiffCast, "S435"))
        \(member("Ron", "Wyden", "D", "OR", "Not Voting", "S247"))
          </members>
        </roll_call_vote>
        """.utf8)
    }

    private let padilla = Representative(
        name: "Alex Padilla", party: .democrat, office: .senator, state: "California",
        bioguideID: "P000145", officeLatitude: 0, officeLongitude: 0
    )

    // MARK: - Wiring

    private func tearDown() { SenateStubProtocol.handler = nil }

    /// A Senate.gov that serves `files` by path and 404s anything else.
    private func serve(_ files: [String: Data], log: RequestLog? = nil) {
        SenateStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            log?.add(path)
            if let body = files[path] { return (200, body) }
            return (404, Data("Not Found".utf8))
        }
    }

    private func service(on today: Date = SenateServiceTests.december2026) -> SenateService {
        var service = SenateService()
        service.session = SenateStubProtocol.makeSession()
        service.today = { today }
        return service
    }

    private static let menuPath = "/legislative/LIS/roll_call_lists/vote_menu_"
    private static func votePath(_ congress: Int, _ session: Int, _ number: Int) -> String {
        SenateService.voteURL(congress: congress, session: session, rollCall: number).path
    }

    /// Senate.gov as it was in December 2026: both of the 119th Congress's
    /// sessions, and every roll call the menus name as a passage vote.
    private var december2026Files: [String: Data] {
        [
            Self.menuPath + "119_2.xml": Self.menu119Session2,
            Self.menuPath + "119_1.xml": Self.menu119Session1,
            Self.votePath(119, 2, 270): Self.detail(congress: 119, session: 2, number: 270, measure: "H.R. 2347", padillaCast: "Yea"),
            Self.votePath(119, 2, 269): Self.detail(congress: 119, session: 2, number: 269, measure: "H.Con.Res. 93", padillaCast: "Nay"),
            Self.votePath(119, 2, 250): Self.detail(congress: 119, session: 2, number: 250, measure: "S. 4668", padillaCast: "Yea", date: "September 28, 2026,  01:45 PM"),
            Self.votePath(119, 1, 659): Self.detail(congress: 119, session: 1, number: 659, measure: "H.R. 4", padillaCast: "Nay", date: "July 17, 2025,  02:30 AM"),
        ]
    }

    private static func key(_ vote: VoteRecord) -> String {
        "\(vote.congress ?? 0)-\(vote.type ?? "")-\(vote.number ?? "")"
    }

    // MARK: - Reading a senator's votes

    @Test func aSenatorsHistoryIsTheirPassageVotesNewestFirst() async throws {
        defer { tearDown() }
        let log = RequestLog()
        serve(december2026Files, log: log)

        let votes = try await service().votingHistory(for: padilla)

        // Cloture, a motion to table and nominations are left out; the second
        // session's votes come before the first's.
        #expect(votes.map(Self.key) == ["119-hr-2347", "119-hconres-93", "119-s-4668", "119-hr-4"])
        #expect(votes.map(\.position) == [.yea, .nay, .yea, .nay])
        // The question loses the line break Senate.gov leaves inside it.
        #expect(votes.first?.question == "On Passage of the Bill")
        // "November 19, 2026,  09:30 PM" (two spaces) is Washington time.
        var eastern = Calendar(identifier: .gregorian)
        eastern.timeZone = TimeZone(identifier: "America/New_York")!
        let parts = eastern.dateComponents([.year, .month, .day, .hour, .minute], from: votes[0].date)
        #expect([parts.year, parts.month, parts.day, parts.hour, parts.minute] == [2026, 11, 19, 21, 30])
        // With no Congress.gov title to hand, the roll call's own short title is used.
        #expect(votes[0].billTitle == "Survivors Tax Relief Act — H.R. 2347")
        // Only the sitting Congress is read in December.
        #expect(!log.all.contains { $0.contains("_118_") || $0.contains("_120_") })
    }

    @Test func theSecondSenatorFromAStateGetsTheirOwnPosition() async throws {
        defer { tearDown() }
        serve(december2026Files)
        let schiff = Representative(name: "Adam B. Schiff", party: .democrat, office: .senator, state: "CA",
                                    officeLatitude: 0, officeLongitude: 0)

        let votes = try await service().votingHistory(for: schiff, limit: 2)

        #expect(votes.map(\.position) == [.nay, .yea])
    }

    @Test func congressGovTitlesNameTheMeasureWhenTheyResolve() async throws {
        defer { tearDown() }
        serve(december2026Files)
        var service = service()
        service.resolveTitle = { congress, type, number in
            (congress, type, number) == (119, "hr", "2347") ? "Survivors of Sexual Assault Relief Act" : nil
        }

        let votes = try await service.votingHistory(for: padilla, limit: 1)

        #expect(votes.first?.billTitle.contains("Survivors of Sexual Assault Relief Act") == true)
        #expect(votes.first?.billTitle.contains("2347") == true)
    }

    /// In a new Congress's first weeks its own record is thin, so the previous
    /// Congress's votes fill it out, newest Congress first. A session that
    /// hasn't begun has no menu, which isn't a failure.
    @Test func aNewCongressStillReadsTheLastOnesVotes() async throws {
        defer { tearDown() }
        var files = december2026Files
        files[Self.menuPath + "120_1.xml"] = Self.menu120Session1
        files[Self.votePath(120, 1, 2)] = Self.detail(congress: 120, session: 1, number: 2, measure: "S. 5", padillaCast: "Yea", date: "January 4, 2027,  03:00 PM")
        let log = RequestLog()
        serve(files, log: log)

        let votes = try await service(on: Self.january2027).votingHistory(for: padilla, limit: 3)

        #expect(votes.map(Self.key) == ["120-s-5", "119-hr-2347", "119-hconres-93"])
        #expect(log.all.contains(Self.menuPath + "120_2.xml"))
    }

    @Test func aSenatorMissingFromTheRosterHasNoVotesButNoFailure() async throws {
        defer { tearDown() }
        serve(december2026Files)
        let appointee = Representative(name: "Jane Doe", party: .democrat, office: .senator, state: "California",
                                       officeLatitude: 0, officeLongitude: 0)

        let votes = try await service().votingHistory(for: appointee)

        #expect(votes.isEmpty)
    }

    @Test func representativesAndSampleMembersAreNotLookedUp() async throws {
        defer { tearDown() }
        let log = RequestLog()
        serve(december2026Files, log: log)
        let houseMember = Representative(name: "Ami Bera", party: .democrat, office: .representative,
                                         state: "California", district: 7, officeLatitude: 0, officeLongitude: 0)
        let nowhere = Representative(name: "Alex Padilla", party: .democrat, office: .senator,
                                     state: "Atlantis", officeLatitude: 0, officeLongitude: 0)

        #expect(try await service().votingHistory(for: houseMember).isEmpty)
        #expect(try await service().votingHistory(for: nowhere).isEmpty)
        #expect(log.all.isEmpty)
    }

    // MARK: - When Senate.gov can't be read

    @Test func aRefusedRequestIsAFailureNotAnEmptyRecord() async {
        defer { tearDown() }
        SenateStubProtocol.handler = { _ in (403, Self.accessDenied) }

        await #expect(throws: VoteLoadFailure.refused) {
            try await service().votingHistory(for: padilla)
        }
        await #expect(throws: VoteLoadFailure.refused) {
            try await service().billTally(congress: 119, session: 2, rollCall: 270)
        }
    }

    @Test func noConnectionIsAFailureToo() async {
        defer { tearDown() }
        SenateStubProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        await #expect(throws: VoteLoadFailure.unreachable) {
            try await service().votingHistory(for: padilla)
        }
        await #expect(throws: VoteLoadFailure.unreachable) {
            try await service().billTally(congress: 119, session: 2, rollCall: 270)
        }
    }

    /// A page that isn't XML — an error page served with 200 — can't be read.
    @Test func anUnreadablePageIsAFailure() async {
        defer { tearDown() }
        SenateStubProtocol.handler = { _ in (200, Data("<html><body>Service Unavailable".utf8)) }

        await #expect(throws: VoteLoadFailure.unreachable) {
            try await service().votingHistory(for: padilla)
        }
    }

    /// The menus can load and every roll call still be turned away.
    @Test func refusedRollCallsAreAFailureEvenWhenTheMenusLoad() async {
        defer { tearDown() }
        let menus = december2026Files.filter { $0.key.hasPrefix(Self.menuPath) }
        SenateStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if let menu = menus[path] { return (200, menu) }
            return (403, Self.accessDenied)
        }

        await #expect(throws: VoteLoadFailure.refused) {
            try await service().votingHistory(for: padilla)
        }
    }

    /// One roll call turned away among others that load is simply left out.
    @Test func oneRefusedRollCallAmongOthersIsLeftOut() async throws {
        defer { tearDown() }
        let files = december2026Files
        let refused = Self.votePath(119, 2, 269)
        SenateStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == refused { return (403, Self.accessDenied) }
            if let body = files[path] { return (200, body) }
            return (404, Data())
        }

        let votes = try await service().votingHistory(for: padilla)

        #expect(votes.map(Self.key) == ["119-hr-2347", "119-s-4668", "119-hr-4"])
    }

    @Test func aRefusalOutweighsAnUnreachableSession() {
        #expect(VoteLoadFailure.combined([.unreachable, .refused, .unreachable]) == .refused)
        #expect(VoteLoadFailure.combined([.unreachable]) == .unreachable)
        #expect(VoteLoadFailure.combined([]) == nil)
    }

    // MARK: - A bill's Senate roll call

    @Test func aBillsTallyCarriesTheWholeRoster() async throws {
        defer { tearDown() }
        serve(december2026Files)

        let tally = try #require(await service().billTally(congress: 119, session: 2, rollCall: 270))

        #expect(tally.chamber == .senate)
        #expect(tally.question == "On Passage of the Bill")
        #expect(tally.result == "Bill Passed")
        #expect(tally.date != nil)
        #expect((tally.total, tally.yea, tally.nay, tally.notVoting) == (3, 1, 1, 1))
        let padillaRow = try #require(tally.memberVotes.first { $0.name == "Alex Padilla" })
        #expect(padillaRow.id == MemberVote.matchKey(state: "California", lastName: "Padilla"))
        #expect(padillaRow.party == .democrat)
        #expect(padillaRow.state == "CA")
    }

    @Test func aRollCallThatIsntThereIsAFailureNotAnEmptyTally() async {
        defer { tearDown() }
        serve([:])

        await #expect(throws: VoteLoadFailure.unreachable) {
            try await service().billTally(congress: 119, session: 2, rollCall: 999)
        }
    }

    // MARK: - Through CongressService

    private func congressService() -> CongressService {
        var congress = CongressService()
        congress.apiKey = "test-key"
        congress.session = SenateStubProtocol.makeSession()
        congress.senateService.session = SenateStubProtocol.makeSession()
        congress.today = { Self.december2026 }
        return congress
    }

    /// Congress.gov answers `{}` (no bills, no titles); Senate.gov turns
    /// everything away, as it does for some networks.
    private func refuseSenateGov(house: String = "{}") {
        SenateStubProtocol.handler = { request in
            if request.url?.host == "www.senate.gov" { return (403, Self.accessDenied) }
            return (200, Data(house.utf8))
        }
    }

    @Test func aSenatorWhoseVotesWereRefusedIsMarkedSo() async {
        defer { tearDown() }
        refuseSenateGov()

        let profile = await congressService().enrichedProfile(for: padilla)

        #expect(profile.keyVotes.isEmpty)
        #expect(profile.voteLoadFailure == .refused)
    }

    @Test func aSenatorWhoseVotesLoadedIsNotMarked() async {
        defer { tearDown() }
        let files = december2026Files
        SenateStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.url?.host == "www.senate.gov" {
                return files[path].map { (200, $0) } ?? (404, Data())
            }
            return (200, Data("{}".utf8))
        }

        let profile = await congressService().enrichedProfile(for: padilla)

        #expect(profile.keyVotes.count == 4)
        #expect(profile.voteLoadFailure == nil)
    }

    private func actions(_ votes: String) throws -> BillActionsResponse {
        try JSONDecoder().decode(BillActionsResponse.self, from: Data(#"{"actions":[{"text":"Passed","recordedVotes":[\#(votes)]}]}"#.utf8))
    }

    /// A bill whose only roll call is the Senate's must not read "passed
    /// without a recorded vote" when that roll call was merely refused.
    @Test func aBillsRefusedSenateRollCallMakesTheOutcomeIncomplete() async throws {
        defer { tearDown() }
        refuseSenateGov()
        let feed = try actions(#"{"chamber":"Senate","congress":119,"date":"2026-11-20T02:30:00Z","rollNumber":270,"sessionNumber":2}"#)

        let outcome = await congressService().billVote(congress: 119, actions: feed)

        guard case .incomplete(let recorded, let missing) = outcome else {
            Issue.record("Expected an incomplete outcome, got \(outcome)")
            return
        }
        #expect(recorded.isEmpty)
        #expect(missing == .senate)
    }

    @Test func theHouseTallyStillShowsBesideARefusedSenateOne() async throws {
        defer { tearDown() }
        refuseSenateGov(house: #"{"houseRollCallVoteMemberVotes":{"voteQuestion":"On Passage","result":"Passed","startDate":"2026-07-01T12:00:00-04:00","results":[{"bioguideID":"B001287","firstName":"Ami","lastName":"Bera","voteParty":"D","voteState":"CA","voteCast":"Aye"}]}}"#)
        let feed = try actions(#"""
            {"chamber":"House","congress":119,"date":"2026-07-01T16:00:00Z","rollNumber":180,"sessionNumber":2},
            {"chamber":"Senate","congress":119,"date":"2026-11-20T02:30:00Z","rollNumber":270,"sessionNumber":2}
            """#)

        let outcome = await congressService().billVote(congress: 119, actions: feed)

        guard case .incomplete(let recorded, let missing) = outcome else {
            Issue.record("Expected an incomplete outcome, got \(outcome)")
            return
        }
        #expect(recorded.map(\.chamber) == [.house])
        #expect(missing == .senate)
        let bera = Representative(name: "Ami Bera", party: .democrat, office: .representative, state: "California",
                                  district: 7, bioguideID: "B001287", officeLatitude: 0, officeLongitude: 0)
        #expect(AlignmentCalculator.position(of: bera, in: outcome) == .yea)
    }

    @Test func aBillsReadableSenateRollCallIsRecorded() async throws {
        defer { tearDown() }
        let files = december2026Files
        SenateStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            return files[path].map { (200, $0) } ?? (200, Data("{}".utf8))
        }
        let feed = try actions(#"{"chamber":"Senate","congress":119,"date":"2026-11-20T02:30:00Z","rollNumber":270,"sessionNumber":2}"#)

        let outcome = await congressService().billVote(congress: 119, actions: feed)

        guard case .recorded(let tallies) = outcome else {
            Issue.record("Expected a recorded outcome, got \(outcome)")
            return
        }
        #expect(tallies.map(\.chamber) == [.senate])
    }

    // MARK: - Keeping what was loaded before

    private func tally(_ chamber: Chamber) -> BillVoteTally {
        BillVoteTally(chamber: chamber, question: "On Passage", date: nil, result: "Passed",
                      memberVotes: [MemberVote(id: "X", name: "X", party: .democrat, state: "CA", position: .yea)])
    }

    @Test func anIncompleteLookupKeepsACachedTallyForTheMissingChamber() {
        let cached = BillVoteOutcome.recorded([tally(.senate), tally(.house)])
        let fresh = BillVoteOutcome.incomplete(recorded: [tally(.house)], unavailable: .senate)

        #expect(fresh.replacing(cached).tallies.map(\.chamber) == [.senate, .house])
        // Nothing better cached: the incomplete outcome stands.
        #expect(fresh.replacing(nil).tallies.map(\.chamber) == [.house])
        #expect(fresh.replacing(.recorded([tally(.house)])).tallies.map(\.chamber) == [.house])
        // A complete lookup always replaces the cache.
        let complete = BillVoteOutcome.recorded([tally(.house)])
        #expect(complete.replacing(cached).tallies.map(\.chamber) == [.house])
    }

    @Test func aFailedRefreshKeepsTheVotesLoadedBefore() {
        let vote = VoteRecord(billTitle: "Laken Riley Act — S. 5", position: .yea, date: Self.december2026,
                              question: "On Passage of the Bill", congress: 119, type: "s", number: "5")
        let before = padilla.withVotes([vote])
        let failed = padilla.withVotes([], failure: .refused)
        let house = Representative(name: "Ami Bera", party: .democrat, office: .representative, state: "California",
                                   district: 7, bioguideID: "B001287", officeLatitude: 0, officeLongitude: 0)

        let kept = RepresentativesStore.keepingLastKnownVotes(in: [failed, house], from: [before, house])

        #expect(kept[0].keyVotes == [vote])
        // Still flagged, so the profile can say these may be out of date.
        #expect(kept[0].voteLoadFailure == .refused)
        #expect(kept[1] == house)
        // Nothing to fall back on: the failure shows as it is.
        let alone = RepresentativesStore.keepingLastKnownVotes(in: [failed], from: [])
        #expect(alone[0].keyVotes.isEmpty)
        #expect(alone[0].voteLoadFailure == .refused)
        // A refresh that worked is taken as it is, even if it found nothing new.
        let fresh = padilla.withVotes([])
        #expect(RepresentativesStore.keepingLastKnownVotes(in: [fresh], from: [before])[0].keyVotes.isEmpty)
    }

    @Test func theFailureSurvivesCopiesOfTheProfile() {
        let failed = padilla.withVotes([], failure: .unreachable)
        #expect(failed.withCommittees(["Judiciary"]).voteLoadFailure == .unreachable)
        #expect(failed.withContact(ContactInfo(officeAddress: nil, phone: nil, website: nil)).voteLoadFailure == .unreachable)
        #expect(failed.withCoordinate(latitude: 38.9, longitude: -77.0).voteLoadFailure == .unreachable)
        #expect(failed.withVotes([]).voteLoadFailure == nil)
    }

    // MARK: - Caches written by earlier versions

    @Test func aDelegationCachedBeforeTheFailureFieldStillDecodes() throws {
        let encoded = try JSONEncoder().encode(padilla.withVotes([], failure: .refused))
        var object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["voteLoadFailure"] as? String == "refused")
        object.removeValue(forKey: "voteLoadFailure")
        let old = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(Representative.self, from: old)

        #expect(decoded.voteLoadFailure == nil)
        #expect(decoded.name == "Alex Padilla")
    }

    @Test func anIncompleteOutcomeRoundTripsThroughTheCache() throws {
        let outcome = BillVoteOutcome.incomplete(recorded: [tally(.house)], unavailable: .senate)
        let decoded = try JSONDecoder().decode(BillVoteOutcome.self, from: JSONEncoder().encode(outcome))
        guard case .incomplete(let recorded, let missing) = decoded else {
            Issue.record("Expected an incomplete outcome, got \(decoded)")
            return
        }
        #expect(recorded == [tally(.house)])
        #expect(missing == .senate)
    }
}
