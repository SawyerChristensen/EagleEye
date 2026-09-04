//
//  StortingServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `StortingService` that don't need a live network fixture:
//
//    • the `/dagensrepresentanter`, `/saker`, `/sak`, `/voteringer`, and
//      `/voteringsresultat` decode seams (`decodeMembers` / `decodeBills` /
//      `decodeBillDetail` / `decodeVotes` / `decodeVoteDetail`), with inline
//      fixtures shaped like the API's `?format=json` responses — including a
//      one-element `*_liste` arriving as a bare object and ids arriving as
//      either JSON numbers or quoted strings;
//    • the lenient `STDate` parser (ISO + legacy `/Date(ms±zone)/`) and the
//      `StortingSession` label logic;
//    • the `NorwayVotePosition` API-string mapping and the `NorwayVote` /
//      `NorwayBill` / `NorwayMember` derived properties.
//
//  The wire-format field set is modelled from data.stortinget.no's published
//  docs and is NOT yet live-verified — a live-verification subtask on the
//  standing "another country" task will reconcile these fixtures with real
//  responses.
//

import XCTest
@testable import Politica

final class StortingServiceTests: XCTestCase {

    // MARK: - Members (`GET /dagensrepresentanter`)

    private let representanterFixture = Data("""
    {
      "versjon": "1.6",
      "dagensrepresentanter_liste": [
        {
          "id": "JGS",
          "fornavn": "Jonas Gahr",
          "etternavn": "Støre",
          "kjoenn": "mann",
          "foedselsdato": "1960-08-25T00:00:00",
          "parti": { "id": "A", "navn": "Arbeiderpartiet" },
          "fylke": { "id": "Oslo", "navn": "Oslo" },
          "vara_representant": false
        },
        {
          "id": "VARA1",
          "fornavn": "Kari",
          "etternavn": "Nordmann",
          "parti": { "id": "H", "navn": "Høyre" },
          "fylke": { "id": "Hordaland", "navn": "Hordaland" },
          "vara_representant": true
        },
        {
          "id": "",
          "fornavn": "Ingen",
          "etternavn": "Id",
          "parti": { "id": "V", "navn": "Venstre" }
        },
        {
          "id": "NOPARTY",
          "fornavn": "Uten",
          "etternavn": "Parti"
        }
      ]
    }
    """.utf8)

    func testDecodesRepresentanter() {
        let members = StortingService.decodeMembers(representanterFixture)
        // The blank-id row and the no-party row are dropped.
        XCTAssertEqual(members.count, 2)

        guard let jonas = members.first(where: { $0.personID == "JGS" }) else {
            return XCTFail("expected Jonas Gahr Støre")
        }
        XCTAssertEqual(jonas.name, "Jonas Gahr Støre")
        XCTAssertEqual(jonas.party, "A")
        XCTAssertEqual(jonas.partyName, "Arbeiderpartiet")
        XCTAssertEqual(jonas.constituency, "Oslo")
        XCTAssertEqual(jonas.birthYear, 1960)
        XCTAssertEqual(jonas.gender, "mann")
        XCTAssertFalse(jonas.isSubstitute)
        XCTAssertEqual(jonas.roleDescription, "Stortingsrepresentant · A")
        XCTAssertEqual(jonas.portraitURL?.absoluteString,
                       "https://data.stortinget.no/eksport/personbilde?personid=JGS&storrelse=stort")
        XCTAssertEqual(jonas.publicProfileURL?.absoluteString,
                       "https://www.stortinget.no/no/Representanter-og-komiteer/Representantene/Representant/?perid=JGS")

        guard let vara = members.first(where: { $0.personID == "VARA1" }) else {
            return XCTFail("expected the substitute row")
        }
        XCTAssertTrue(vara.isSubstitute)
        XCTAssertEqual(vara.roleDescription, "Vararepresentant · H")
    }

    func testDecodeMembersHandlesSingleObjectInsteadOfArray() {
        let json = Data("""
        {
          "dagensrepresentanter_liste": {
            "id": "SOLO",
            "fornavn": "Solo",
            "etternavn": "Representant",
            "parti": { "id": "SV", "navn": "Sosialistisk Venstreparti" }
          }
        }
        """.utf8)
        let members = StortingService.decodeMembers(json)
        XCTAssertEqual(members.count, 1)
        XCTAssertEqual(members.first?.name, "Solo Representant")
        XCTAssertEqual(members.first?.party, "SV")
    }

    func testDecodeMembersReturnsEmptyOnGarbage() {
        XCTAssertTrue(StortingService.decodeMembers(Data("not json".utf8)).isEmpty)
    }

    // MARK: - Bills (`GET /saker`)

    private let sakerFixture = Data("""
    {
      "saker_liste": [
        {
          "id": 98765,
          "tittel": "Statsbudsjettet   2025",
          "korttittel": "Statsbudsjettet 2025",
          "henvisning": "Prop. 1 S (2024-2025)",
          "status": "til_behandling",
          "type": "budsjett",
          "dokumentgruppe": "proposisjon",
          "behandlet_sesjon_id": "2024-2025",
          "sist_oppdatert_dato": "2024-11-20T14:03:00",
          "komite": { "id": "FINANS", "navn": "Finanskomiteen" }
        },
        {
          "id": "98700",
          "tittel": "Representantforslag om et eller annet",
          "henvisning": "Dok. 8:12 S (2024-2025)",
          "status": "mottatt",
          "sist_oppdatert_dato": "2024-10-02T09:00:00"
        },
        { "tittel": "Uten id" }
      ]
    }
    """.utf8)

    func testDecodesSaker() {
        let bills = StortingService.decodeBills(sakerFixture)
        // The row with no id is dropped.
        XCTAssertEqual(bills.count, 2)

        guard let budget = bills.first(where: { $0.caseID == "98765" }) else {
            return XCTFail("expected case 98765")
        }
        // Whitespace runs in the title are collapsed.
        XCTAssertEqual(budget.title, "Statsbudsjettet 2025")
        XCTAssertEqual(budget.designation, "Prop. 1 S (2024-2025)")
        XCTAssertEqual(budget.committee, "Finanskomiteen")
        XCTAssertEqual(budget.session, "2024-2025")
        XCTAssertEqual(budget.statusDescription, "Prop. 1 S (2024-2025) · Til behandling")
        XCTAssertEqual(budget.publicURL?.absoluteString,
                       "https://www.stortinget.no/no/Saker-og-publikasjoner/Saker/Sak/?p=98765")
        XCTAssertNotNil(budget.lastUpdated)
        // korttittel that only differs by whitespace collapses away.
        XCTAssertNil(budget.shortTitle)

        guard let repForslag = bills.first(where: { $0.caseID == "98700" }) else {
            return XCTFail("expected case 98700")
        }
        XCTAssertEqual(repForslag.designation, "Dok. 8:12 S (2024-2025)")
        XCTAssertEqual(repForslag.statusDescription, "Dok. 8:12 S (2024-2025) · Mottatt")
    }

    func testRecentBillsSortsByLastUpdatedInDecodeSeamOrder() {
        // `decodeBills` keeps document order; the newest-first sort is applied by
        // `recentBills`. Assert the raw decode order here and the derived dates
        // so the sort key is exercised.
        let bills = StortingService.decodeBills(sakerFixture)
        XCTAssertEqual(bills.map(\.caseID), ["98765", "98700"])
        XCTAssertGreaterThan(bills[0].lastUpdated ?? .distantPast,
                             bills[1].lastUpdated ?? .distantPast)
    }

    func testDecodesSakDetailFromTopLevelObject() {
        let json = Data("""
        {
          "id": 98765,
          "tittel": "Statsbudsjettet 2025",
          "korttittel": "Budsjett",
          "henvisning": "Prop. 1 S (2024-2025)",
          "parentestekst": "Regjeringens forslag til statsbudsjett.",
          "status": "behandlet",
          "type": "budsjett",
          "dokumentgruppe": "proposisjon",
          "behandlet_sesjon_id": "2024-2025",
          "sist_oppdatert_dato": "/Date(1732111380000+0100)/",
          "komite": { "id": "FINANS", "navn": "Finanskomiteen" }
        }
        """.utf8)
        let bill = StortingService.decodeBillDetail(json)
        XCTAssertEqual(bill?.caseID, "98765")
        XCTAssertEqual(bill?.designation, "Prop. 1 S (2024-2025)")
        XCTAssertEqual(bill?.summary, "Regjeringens forslag til statsbudsjett.")
        XCTAssertEqual(bill?.shortTitle, "Budsjett")
        XCTAssertEqual(bill?.statusDescription, "Prop. 1 S (2024-2025) · Behandlet")
        // The legacy /Date(...)/ stamp parses.
        XCTAssertNotNil(bill?.lastUpdated)
    }

    func testDecodesSakDetailFromWrapperKey() {
        let json = Data("""
        { "sak": { "id": "42", "tittel": "Innpakket sak", "status": "trukket" } }
        """.utf8)
        let bill = StortingService.decodeBillDetail(json)
        XCTAssertEqual(bill?.caseID, "42")
        XCTAssertEqual(bill?.title, "Innpakket sak")
        XCTAssertEqual(bill?.designation, "Sak 42")
        XCTAssertEqual(bill?.statusDescription, "Sak 42 · Trukket")
    }

    func testDecodeBillDetailReturnsNilOnGarbage() {
        XCTAssertNil(StortingService.decodeBillDetail(Data("not json".utf8)))
        XCTAssertNil(StortingService.decodeBillDetail(Data(#"{"tittel":"x"}"#.utf8)))
    }

    // MARK: - Votes (`GET /voteringer`)

    private let voteringerFixture = Data("""
    {
      "sak_votering_liste": [
        {
          "votering_id": 87654,
          "sak_id": 98765,
          "antall_for": 85,
          "antall_mot": 84,
          "antall_ikke_tilstede": 0,
          "dato": "2024-12-05T15:30:00",
          "vedtatt": true,
          "personlig_votering": true,
          "votering_tema": "Forslag nr. 1 fra Høyre",
          "votering_resultat_type_tekst": "Bifalt"
        },
        { "sak_id": 98765 }
      ]
    }
    """.utf8)

    func testDecodesVoteringer() {
        let votes = StortingService.decodeVotes(voteringerFixture)
        // The row with no votering_id is dropped.
        XCTAssertEqual(votes.count, 1)
        let vote = votes[0]
        XCTAssertEqual(vote.voteID, "87654")
        XCTAssertEqual(vote.caseID, "98765")
        XCTAssertEqual(vote.designation, "Forslag nr. 1 fra Høyre")
        XCTAssertEqual(vote.forVotes, 85)
        XCTAssertEqual(vote.againstVotes, 84)
        XCTAssertEqual(vote.absentVotes, 0)
        XCTAssertTrue(vote.adopted)
        XCTAssertTrue(vote.isRollCall)
        XCTAssertTrue(vote.passed)
        XCTAssertEqual(vote.tallyDescription, "For 85 · Mot 84")
        XCTAssertEqual(vote.resultText, "Bifalt")
        XCTAssertNotNil(vote.date)
        XCTAssertTrue(vote.memberVotes.isEmpty)
    }

    func testDecodesVoteDetailRoll() {
        let json = Data("""
        {
          "votering_id": 87654,
          "voteringsresultat_liste": [
            { "votering": "for",
              "representant": { "id": "JGS", "fornavn": "Jonas Gahr", "etternavn": "Støre",
                "parti": { "id": "A", "navn": "Arbeiderpartiet" },
                "fylke": { "id": "Oslo", "navn": "Oslo" } } },
            { "votering": "mot",
              "representant": { "id": "ERS", "fornavn": "Erna", "etternavn": "Solberg",
                "parti": { "id": "H", "navn": "Høyre" } } },
            { "votering": "ikke_tilstede",
              "representant": { "id": "ABC", "fornavn": "Absent", "etternavn": "Rep" } },
            { "votering": "tja",
              "representant": { "id": "XYZ", "fornavn": "Ukjent", "etternavn": "Stemme" } }
          ]
        }
        """.utf8)
        let vote = StortingService.decodeVoteDetail(json, voteID: "unused")
        XCTAssertEqual(vote?.voteID, "87654")
        // The unrecognised "tja" row is dropped.
        XCTAssertEqual(vote?.memberVotes.count, 3)
        XCTAssertEqual(vote?.forVotes, 1)
        XCTAssertEqual(vote?.againstVotes, 1)
        XCTAssertEqual(vote?.absentVotes, 1)
        XCTAssertTrue(vote?.isRollCall ?? false)
        XCTAssertEqual(vote?.memberVotes.first(where: { $0.name == "Jonas Gahr Støre" })?.party, "A")
        XCTAssertEqual(vote?.memberVotes.first(where: { $0.name == "Jonas Gahr Støre" })?.constituency, "Oslo")
    }

    func testDecodeVoteDetailReturnsNilWhenNoUsableRows() {
        XCTAssertNil(StortingService.decodeVoteDetail(Data("not json".utf8), voteID: "x"))
        let json = Data(#"{"voteringsresultat_liste":[{"votering":"???"}]}"#.utf8)
        XCTAssertNil(StortingService.decodeVoteDetail(json, voteID: "x"))
    }

    // MARK: - NorwayVotePosition

    func testVotePositionAPIValueMapping() {
        XCTAssertEqual(NorwayVotePosition(apiValue: " FOR "), .forProposal)
        XCTAssertEqual(NorwayVotePosition(apiValue: "Mot"), .against)
        XCTAssertEqual(NorwayVotePosition(apiValue: "ikke-tilstede"), .absent)
        XCTAssertEqual(NorwayVotePosition(apiValue: "ikke tilstede"), .absent)
        XCTAssertNil(NorwayVotePosition(apiValue: nil))
        XCTAssertNil(NorwayVotePosition(apiValue: "kanskje"))
    }

    // MARK: - StortingSession

    func testSessionLabel() {
        let cal = Calendar(identifier: .gregorian)
        func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
            cal.date(from: DateComponents(year: y, month: m, day: d))!
        }
        // Before October → the session that started the previous year.
        XCTAssertEqual(StortingSession.label(for: date(2025, 3, 1), calendar: cal), "2024-2025")
        // October onward → the new session.
        XCTAssertEqual(StortingSession.label(for: date(2025, 10, 1), calendar: cal), "2025-2026")
        XCTAssertEqual(StortingSession.label(for: date(2025, 9, 30), calendar: cal), "2024-2025")
    }

    // MARK: - STDate

    func testDateParsesISOAndLegacyAndBareDay() {
        XCTAssertNotNil(STDate.parse("2024-12-05T15:30:00"))
        XCTAssertNotNil(STDate.parse("2024-12-05"))
        XCTAssertNotNil(STDate.parse("/Date(1733412600000+0100)/"))
        XCTAssertNotNil(STDate.parse("/Date(1733412600000)/"))
    }

    func testDateTreatsYearOneSentinelAsNil() {
        // The API uses "0001-01-01" for e.g. a living person's date of death.
        XCTAssertNil(STDate.parse("0001-01-01T00:00:00"))
    }

    func testDateReturnsNilForEmptyAndGarbage() {
        XCTAssertNil(STDate.parse(nil))
        XCTAssertNil(STDate.parse(""))
        XCTAssertNil(STDate.parse("ikke en dato"))
        XCTAssertNil(STDate.parse("/Date(abc)/"))
    }

    // MARK: - Errors

    func testServiceErrorsAreUserFacing() {
        XCTAssertFalse((StortingService.ServiceError.badURL.errorDescription ?? "").isEmpty)
        XCTAssertFalse((StortingService.ServiceError.badResponse(500).errorDescription ?? "").isEmpty)
        XCTAssertFalse((StortingService.ServiceError.decodeFailed.errorDescription ?? "").isEmpty)
    }
}
