//
//  RiksdagServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `RiksdagService` that don't need a live network fixture:
//
//    • the `/personlista/`, `/dokumentlista/`, and `/voteringlista/` decode seams
//      (`decodeMembers` / `decodeBills` / `decodeBillDetail` / `decodeVotes` /
//      `decodeVoteDetail`), with inline fixtures shaped like the API's
//      `&utformat=json` responses — including the Riksdag quirk of rendering a
//      one-element collection as a bare object instead of a single-element array;
//    • the lenient `RiksdagDate` parser and the `RiksdagRiksmote` label logic;
//    • the `SwedenVotePosition` API-string mapping and the `SwedenVote` /
//      `SwedenBill` / `SwedenMember` derived properties.
//
//  The wire-format field set is modelled from the published data.riksdagen.se
//  docs and not yet live-verified — a real-response pass is a later subtask.
//

import XCTest
@testable import Politica

final class RiksdagServiceTests: XCTestCase {

    // MARK: - Members (`GET /personlista/`)

    private let personlistaFixture = Data("""
    {
      "personlista": {
        "@antal": "3",
        "person": [
          {
            "intressent_id": "0123456789012",
            "tilltalsnamn": "Anna",
            "efternamn": "Andersson",
            "parti": "S",
            "valkrets": "Stockholms kommun",
            "kon": "kvinna",
            "fodd_ar": "1970",
            "status": "Tjänstgörande riksdagsledamot",
            "bild_url_192": "//data.riksdagen.se/filarkiv/bilder/ledamot/0123_192.jpg"
          },
          {
            "intressent_id": "9998887776665",
            "tilltalsnamn": "Bengt",
            "efternamn": "Bengtsson",
            "parti": "M",
            "valkrets": "Skåne läns södra",
            "status": "Ledig"
          },
          {
            "intressent_id": "",
            "tilltalsnamn": "Ingen",
            "efternamn": "Id",
            "parti": "C",
            "status": "Tjänstgörande riksdagsledamot"
          }
        ]
      }
    }
    """.utf8)

    func testDecodesPersonlista() {
        let members = RiksdagService.decodeMembers(personlistaFixture)
        // The "Ledig" row and the blank-id row are dropped.
        XCTAssertEqual(members.count, 1)

        guard let anna = members.first else { return XCTFail("expected Anna Andersson") }
        XCTAssertEqual(anna.name, "Anna Andersson")
        XCTAssertEqual(anna.party, "S")
        XCTAssertEqual(anna.constituency, "Stockholms kommun")
        XCTAssertEqual(anna.personID, "0123456789012")
        XCTAssertEqual(anna.birthYear, 1970)
        XCTAssertEqual(anna.gender, "kvinna")
        XCTAssertEqual(anna.roleDescription, "Riksdagsledamot · S")
        XCTAssertEqual(anna.portraitURL?.absoluteString,
                       "https://data.riksdagen.se/filarkiv/bilder/ledamot/0123_192.jpg")
    }

    func testDecodeMembersHandlesSingleObjectInsteadOfArray() {
        // The Riksdag renders a one-row `person` as a bare object.
        let json = Data("""
        {
          "personlista": {
            "person": {
              "intressent_id": "1",
              "tilltalsnamn": "Solo",
              "efternamn": "Ledamot",
              "parti": "L",
              "status": "Tjänstgörande riksdagsledamot"
            }
          }
        }
        """.utf8)
        let members = RiksdagService.decodeMembers(json)
        XCTAssertEqual(members.count, 1)
        XCTAssertEqual(members.first?.name, "Solo Ledamot")
        XCTAssertEqual(members.first?.party, "L")
    }

    func testDecodeMembersReturnsEmptyOnGarbage() {
        XCTAssertTrue(RiksdagService.decodeMembers(Data("not json".utf8)).isEmpty)
    }

    // MARK: - Bills (`GET /dokumentlista/`)

    private let dokumentlistaFixture = Data("""
    {
      "dokumentlista": {
        "@traffar": "2",
        "@nasta_sida": "//data.riksdagen.se/dokumentlista/?doktyp=prop&utformat=json&p=2",
        "dokument": [
          {
            "id": "HB03100",
            "dok_id": "HB03100",
            "titel": "Vårändringsbudget   för\\n 2026",
            "undertitel": "Regeringen överlämnar denna proposition till riksdagen",
            "summary": "Ändringar i statens budget för 2026.",
            "rm": "2025/26",
            "beteckning": "100",
            "dokumentnamn": "Proposition",
            "doktyp": "prop",
            "organ": "FiU",
            "status": "Överlämnad",
            "datum": "2026-04-15 00:00:00",
            "dokument_url_html": "//data.riksdagen.se/dokument/HB03100.html"
          },
          {
            "dok_id": "HB0342",
            "titel": "",
            "undertitel": "En proposition utan titel",
            "rm": "2025/26",
            "beteckning": "42",
            "doktyp": "prop",
            "datum": "2026-03-01"
          },
          { "titel": "Ingen dok_id" }
        ]
      }
    }
    """.utf8)

    func testDecodesDokumentlista() {
        let bills = RiksdagService.decodeBills(dokumentlistaFixture)
        // The row with no dok_id / id is dropped.
        XCTAssertEqual(bills.count, 2)

        guard let budget = bills.first(where: { $0.documentID == "HB03100" }) else {
            return XCTFail("expected HB03100")
        }
        // Whitespace/newlines in the title are collapsed.
        XCTAssertEqual(budget.title, "Vårändringsbudget för 2026")
        XCTAssertEqual(budget.designation, "Prop. 2025/26:100")
        XCTAssertEqual(budget.committee, "FiU")
        XCTAssertEqual(budget.summary, "Ändringar i statens budget för 2026.")
        XCTAssertEqual(budget.statusDescription, "Prop. 2025/26:100 · Överlämnad")
        XCTAssertEqual(budget.publicURL?.absoluteString, "https://data.riksdagen.se/dokument/HB03100.html")
        XCTAssertNotNil(budget.date)

        guard let untitled = bills.first(where: { $0.documentID == "HB0342" }) else {
            return XCTFail("expected HB0342")
        }
        // Blank titel → undertitel stands in.
        XCTAssertEqual(untitled.title, "En proposition utan titel")
        XCTAssertEqual(untitled.designation, "Prop. 2025/26:42")
    }

    func testDecodesBillDetailFromDokumentstatusWrapper() {
        let json = Data("""
        {
          "dokumentstatus": {
            "dokument": {
              "dok_id": "HB03100",
              "titel": "Vårändringsbudget för 2026",
              "rm": "2025/26",
              "beteckning": "100",
              "doktyp": "prop",
              "organ": "FiU",
              "status": "Bordlagd",
              "datum": "2026-04-15"
            }
          }
        }
        """.utf8)
        let bill = RiksdagService.decodeBillDetail(json)
        XCTAssertEqual(bill?.documentID, "HB03100")
        XCTAssertEqual(bill?.designation, "Prop. 2025/26:100")
        XCTAssertEqual(bill?.statusDescription, "Prop. 2025/26:100 · Bordlagd")
    }

    func testDecodeBillDetailReturnsNilOnGarbage() {
        XCTAssertNil(RiksdagService.decodeBillDetail(Data("not json".utf8)))
        XCTAssertNil(RiksdagService.decodeBillDetail(Data(#"{"dokumentstatus":{"dokument":{"titel":"x"}}}"#.utf8)))
    }

    // MARK: - Votes (`GET /voteringlista/`)

    private let groupedVoteringFixture = Data("""
    {
      "voteringlista": {
        "votering": [
          {
            "votering_id": "AA11-1",
            "rm": "2025/26",
            "beteckning": "FiU10",
            "punkt": "1",
            "avser": "sakfrågan",
            "datum": "2026-04-10",
            "Ja": "170",
            "Nej": "140",
            "Avstår": "19",
            "Frånvarande": "20"
          },
          { "beteckning": "NoId" }
        ]
      }
    }
    """.utf8)

    func testDecodesGroupedVotering() {
        let votes = RiksdagService.decodeVotes(groupedVoteringFixture)
        XCTAssertEqual(votes.count, 1)
        let vote = votes[0]
        XCTAssertEqual(vote.voteID, "AA11-1")
        XCTAssertEqual(vote.designation, "FiU10, punkt 1")
        XCTAssertEqual(vote.yesVotes, 170)
        XCTAssertEqual(vote.noVotes, 140)
        XCTAssertEqual(vote.abstainVotes, 19)
        XCTAssertEqual(vote.absentVotes, 20)
        XCTAssertTrue(vote.passed)
        XCTAssertEqual(vote.tallyDescription, "Ja 170 · Nej 140")
        XCTAssertTrue(vote.memberVotes.isEmpty)
        XCTAssertNotNil(vote.date)
    }

    func testDecodesVoteDetailRoll() {
        let json = Data("""
        {
          "voteringlista": {
            "votering": [
              { "votering_id": "AA11-1", "beteckning": "FiU10", "punkt": "1", "rm": "2025/26",
                "datum": "2026-04-10", "namn": "Anna Andersson", "parti": "S", "valkrets": "Stockholms kommun",
                "intressent_id": "0123456789012", "rost": "Ja" },
              { "votering_id": "AA11-1", "fornamn": "Bengt", "efternamn": "Bengtsson", "parti": "M",
                "intressent_id": "999", "rost": "Nej" },
              { "votering_id": "AA11-1", "namn": "Cecilia Ceder", "parti": "C", "rost": "Avstår" },
              { "votering_id": "AA11-1", "namn": "David Dahl", "parti": "V", "rost": "Frånvarande" },
              { "votering_id": "AA11-1", "namn": "Okänd Röst", "parti": "L", "rost": "???" }
            ]
          }
        }
        """.utf8)
        let vote = RiksdagService.decodeVoteDetail(json, voteID: "AA11-1")
        XCTAssertEqual(vote?.voteID, "AA11-1")
        // The unrecognised "???" row is dropped.
        XCTAssertEqual(vote?.memberVotes.count, 4)
        XCTAssertEqual(vote?.yesVotes, 1)
        XCTAssertEqual(vote?.noVotes, 1)
        XCTAssertEqual(vote?.abstainVotes, 1)
        XCTAssertEqual(vote?.absentVotes, 1)
        XCTAssertEqual(vote?.designation, "FiU10, punkt 1")
        XCTAssertEqual(vote?.memberVotes.first(where: { $0.name == "Bengt Bengtsson" })?.party, "M")
        XCTAssertFalse(vote?.passed ?? true)
    }

    func testDecodeVoteDetailReturnsNilWhenNoRowsMatch() {
        XCTAssertNil(RiksdagService.decodeVoteDetail(Data("not json".utf8), voteID: "x"))
        let json = Data(#"{"voteringlista":{"votering":[{"votering_id":"other","rost":"Ja"}]}}"#.utf8)
        XCTAssertNil(RiksdagService.decodeVoteDetail(json, voteID: "mine"))
    }

    // MARK: - SwedenVotePosition

    func testVotePositionAPIValueMapping() {
        XCTAssertEqual(SwedenVotePosition(apiValue: " JA "), .yes)
        XCTAssertEqual(SwedenVotePosition(apiValue: "Nej"), .no)
        XCTAssertEqual(SwedenVotePosition(apiValue: "Avstår"), .abstain)
        XCTAssertEqual(SwedenVotePosition(apiValue: "franvarande"), .absent)
        XCTAssertNil(SwedenVotePosition(apiValue: nil))
        XCTAssertNil(SwedenVotePosition(apiValue: "kanske"))
    }

    // MARK: - RiksdagRiksmote

    func testRiksmoteLabel() {
        let cal = Calendar(identifier: .gregorian)
        func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
            cal.date(from: DateComponents(year: y, month: m, day: d))!
        }
        // Before September → the riksmöte that started the previous year.
        XCTAssertEqual(RiksdagRiksmote.label(for: date(2026, 3, 1), calendar: cal), "2025/26")
        // September onward → the new riksmöte.
        XCTAssertEqual(RiksdagRiksmote.label(for: date(2026, 10, 1), calendar: cal), "2026/27")
        // Year rolls to a two-digit "00".
        XCTAssertEqual(RiksdagRiksmote.label(for: date(1999, 12, 1), calendar: cal), "1999/00")
    }

    // MARK: - RiksdagDate

    func testDateParsesDateTimeAndBareDay() {
        XCTAssertNotNil(RiksdagDate.parse("2026-03-15 00:00:00"))
        XCTAssertNotNil(RiksdagDate.parse("2026-03-15"))
    }

    func testDateReturnsNilForEmptyAndGarbage() {
        XCTAssertNil(RiksdagDate.parse(nil))
        XCTAssertNil(RiksdagDate.parse(""))
        XCTAssertNil(RiksdagDate.parse("not a date"))
    }

    // MARK: - URL normalisation

    func testNormalizeURLString() {
        XCTAssertEqual(RiksdagService.normalizeURLString("//data.riksdagen.se/x.html"),
                       "https://data.riksdagen.se/x.html")
        XCTAssertEqual(RiksdagService.normalizeURLString("/dokument/y"),
                       "https://data.riksdagen.se/dokument/y")
        XCTAssertEqual(RiksdagService.normalizeURLString("https://example.com/z"),
                       "https://example.com/z")
        XCTAssertNil(RiksdagService.normalizeURLString(nil))
        XCTAssertNil(RiksdagService.normalizeURLString("   "))
    }

    // MARK: - Errors

    func testServiceErrorsAreUserFacing() {
        XCTAssertFalse((RiksdagService.ServiceError.badURL.errorDescription ?? "").isEmpty)
        XCTAssertFalse((RiksdagService.ServiceError.badResponse(500).errorDescription ?? "").isEmpty)
        XCTAssertFalse((RiksdagService.ServiceError.decodeFailed.errorDescription ?? "").isEmpty)
    }
}
