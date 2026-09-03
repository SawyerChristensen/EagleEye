//
//  AustraliaParliamentServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `AustraliaParliamentService` that don't need a live
//  network fixture:
//
//    • the "no bills source" contract — both bills calls throw
//      `.billsSourceUnavailable` (see the service header for why Australia has
//      no keyless federal bills feed);
//    • the lenient `AustraliaParliamentDate` parser;
//    • the TheyVoteForYou `/people`, `/divisions`, and `/divisions/{id}` decode
//      seams (`decodeMembers` / `decodeDivisions` / `decodeDivisionDetail`),
//      with inline fixtures shaped exactly like the `openaustralia/theyvoteforyou`
//      jbuilder templates (`app/views/api/v1/{people,divisions,votes}/**`) —
//      snake_case keys, `{ id, latest_member: { name: { first, last }, … } }`
//      for people, `{ vote, member: { person: { id }, first_name, … } }` for
//      votes. A real-response pass still needs a human with an API key (the
//      live API is Cloudflare-walled from CI).
//

import XCTest
@testable import Politica

final class AustraliaParliamentServiceTests: XCTestCase {

    // MARK: - Bills: no keyless source

    func testRecentBillsThrowsBillsSourceUnavailable() async {
        let service = AustraliaParliamentService()
        do {
            _ = try await service.recentBills()
            XCTFail("recentBills() should throw: Australia has no keyless federal bills feed")
        } catch AustraliaParliamentService.ServiceError.billsSourceUnavailable {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testBillDetailThrowsBillsSourceUnavailable() async {
        let service = AustraliaParliamentService()
        do {
            _ = try await service.billDetail(registerID: "C2024B00123")
            XCTFail("billDetail(registerID:) should throw: no bills source")
        } catch AustraliaParliamentService.ServiceError.billsSourceUnavailable {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testBillsSourceUnavailableHasUserFacingMessage() {
        XCTAssertFalse(
            (AustraliaParliamentService.ServiceError.billsSourceUnavailable.errorDescription ?? "").isEmpty
        )
    }

    // MARK: - Members (`GET /api/v1/people.json`)

    /// Shaped like `people/index.json.jbuilder` → an array of the
    /// `_person.json.jbuilder` partial. No `latest_member_name`, no `state`.
    private let peopleFixture = Data("""
    [
      { "id": 10001,
        "latest_member": { "id": 22001, "name": { "first": "Zali", "last": "Steggall" },
          "electorate": "Warringah", "house": "representatives", "party": "Independent" } },
      { "id": 10002,
        "latest_member": { "id": 22002, "name": { "first": "Larissa", "last": "Waters" },
          "electorate": null, "house": "senate", "party": "Australian Greens" } },
      { "id": 10003,
        "latest_member": { "id": 22003, "name": { "first": "", "last": "" },
          "electorate": "Nowhere", "house": "representatives", "party": "" } }
    ]
    """.utf8)

    func testDecodeMembersMapsHouseRoster() {
        let members = AustraliaParliamentService.decodeMembers(peopleFixture, chamber: .house)

        // Row 2 is a senator (filtered out for a .house request); row 3 has an
        // empty name (dropped).
        XCTAssertEqual(members.count, 1)
        let mp = members[0]
        XCTAssertEqual(mp.name, "Zali Steggall")
        XCTAssertEqual(mp.party, "Independent")
        XCTAssertEqual(mp.chamber, .house)
        XCTAssertEqual(mp.electorate, "Warringah")
        XCTAssertNil(mp.state) // the roster carries no state/territory field
        XCTAssertEqual(mp.personID, 10001)
    }

    func testDecodeMembersMapsSenateRosterAndDropsElectorate() {
        let members = AustraliaParliamentService.decodeMembers(peopleFixture, chamber: .senate)

        XCTAssertEqual(members.count, 1)
        let senator = members[0]
        XCTAssertEqual(senator.name, "Larissa Waters")
        XCTAssertEqual(senator.party, "Australian Greens")
        XCTAssertEqual(senator.chamber, .senate)
        XCTAssertNil(senator.electorate) // senators are elected statewide
        XCTAssertEqual(senator.personID, 10002)
    }

    func testDecodeMembersReturnsEmptyOnGarbageAndEmptyArray() {
        XCTAssertTrue(AustraliaParliamentService.decodeMembers(Data("not json".utf8), chamber: .house).isEmpty)
        XCTAssertTrue(AustraliaParliamentService.decodeMembers(Data("[]".utf8), chamber: .house).isEmpty)
    }

    // MARK: - Divisions list (`GET /api/v1/divisions.json`)

    /// Shaped like `divisions/index.json.jbuilder` → an array of the
    /// `_division.json.jbuilder` partial.
    private let divisionsFixture = Data("""
    [
      { "id": 5001, "house": "representatives", "name": "Migration Amendment Bill 2024 - Second Reading",
        "date": "2024-11-27", "number": 3, "clock_time": "12:30 PM",
        "aye_votes": 78, "no_votes": 62, "possible_turnout": 151, "rebellions": 0, "edited": false },
      { "id": 5002, "house": "representatives", "name": "Adjournment",
        "date": "2024-11-26", "number": 1, "clock_time": null,
        "aye_votes": 70, "no_votes": 71, "possible_turnout": 151, "rebellions": 1, "edited": true }
    ]
    """.utf8)

    func testDecodeDivisionsMapsTallyRows() {
        let divisions = AustraliaParliamentService.decodeDivisions(divisionsFixture, chamber: .house)

        XCTAssertEqual(divisions.count, 2)
        let first = divisions[0]
        XCTAssertEqual(first.divisionID, 5001)
        XCTAssertEqual(first.chamber, .house)
        XCTAssertEqual(first.name, "Migration Amendment Bill 2024 - Second Reading")
        XCTAssertNotNil(first.date)
        XCTAssertEqual(first.ayeCount, 78)
        XCTAssertEqual(first.noCount, 62)
        XCTAssertTrue(first.memberVotes.isEmpty) // list rows carry only the tally
        XCTAssertTrue(first.passed) // 78 > 62, no outcome verdict field

        XCTAssertFalse(divisions[1].passed) // 70 < 71
    }

    func testDecodeDivisionsReturnsEmptyOnGarbage() {
        XCTAssertTrue(AustraliaParliamentService.decodeDivisions(Data("<html>".utf8), chamber: .house).isEmpty)
    }

    // MARK: - Division detail (`GET /api/v1/divisions/{id}.json`)

    /// Shaped like `divisions/show.json.jbuilder`: the `_division` partial plus
    /// `summary` and a `votes` array of `votes/_vote.json.jbuilder`
    /// (`{ vote, member: { id, person: { id }, first_name, last_name, … } }`).
    private let divisionDetailFixture = Data("""
    {
      "id": 5001, "house": "senate", "name": "Some Bill 2024 - Third Reading",
      "date": "2024-11-27", "number": 4, "clock_time": "3:15 PM",
      "aye_votes": 30, "no_votes": 28, "possible_turnout": 76, "rebellions": 0, "edited": false,
      "summary": "That the bill be now read a third time.",
      "votes": [
        { "vote": "aye", "member": { "id": 22001, "person": { "id": 10001 },
          "first_name": "Zali", "last_name": "Steggall", "electorate": "Warringah", "party": "Independent" } },
        { "vote": "no", "member": { "id": 22002, "person": { "id": 10002 },
          "first_name": "Larissa", "last_name": "Waters", "electorate": null, "party": "Australian Greens" } },
        { "vote": "tellaye", "member": { "id": 22003, "person": { "id": 10003 },
          "first_name": "Anne", "last_name": "Aly", "electorate": "Cowan", "party": "Australian Labor Party" } },
        { "vote": "no", "member": { "id": null, "person": null, "first_name": "Ghost", "last_name": "Member" } }
      ]
    }
    """.utf8)

    func testDecodeDivisionDetailMapsMemberVotes() {
        guard let division = AustraliaParliamentService.decodeDivisionDetail(divisionDetailFixture) else {
            return XCTFail("expected a decoded division")
        }

        XCTAssertEqual(division.divisionID, 5001)
        XCTAssertEqual(division.chamber, .senate)
        XCTAssertEqual(division.name, "Some Bill 2024 - Third Reading")
        XCTAssertNil(division.outcome) // Hansard `summary` text is not an outcome verdict
        XCTAssertNotNil(division.date)
        XCTAssertEqual(division.ayeCount, 30) // taken from `aye_votes`, not derived
        XCTAssertEqual(division.noCount, 28)

        // The last row has no `member.id`/`member.person.id` → dropped.
        XCTAssertEqual(division.memberVotes.count, 3)

        // `member.person.id` (the stable person id) is preferred over the
        // per-term `member.id`.
        XCTAssertEqual(division.memberVotes[0].id, 10001)
        XCTAssertEqual(division.memberVotes[0].name, "Zali Steggall")
        XCTAssertEqual(division.memberVotes[0].position, .aye)
        XCTAssertEqual(division.memberVotes[1].position, .no)
        // A teller ("tellaye") is counted with its side.
        XCTAssertEqual(division.memberVotes[2].id, 10003)
        XCTAssertEqual(division.memberVotes[2].name, "Anne Aly")
        XCTAssertEqual(division.memberVotes[2].position, .aye)

        XCTAssertTrue(division.passed) // outcome nil → 30 > 28
    }

    func testDecodeDivisionDetailReturnsNilOnGarbage() {
        XCTAssertNil(AustraliaParliamentService.decodeDivisionDetail(Data("not json".utf8)))
        XCTAssertNil(AustraliaParliamentService.decodeDivisionDetail(Data("[]".utf8)))
    }

    // MARK: - Date parsing

    func testParsesBareDate() {
        XCTAssertNotNil(AustraliaParliamentDate.parse("2024-11-27"))
    }

    func testParsesISOTimestamp() {
        XCTAssertNotNil(AustraliaParliamentDate.parse("2024-11-27T00:00:00Z"))
    }

    func testRejectsEmptyNilAndGarbage() {
        XCTAssertNil(AustraliaParliamentDate.parse(nil))
        XCTAssertNil(AustraliaParliamentDate.parse(""))
        XCTAssertNil(AustraliaParliamentDate.parse("not a date"))
        XCTAssertNil(AustraliaParliamentDate.parse("2024-13-99"))
    }
}
