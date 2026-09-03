//
//  TweedeKamerServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `TweedeKamerService` that don't need a live network
//  fixture:
//
//    • the `Persoon`, `Zaak`, and `Besluit` decode seams (`decodeMembers` /
//      `decodeBills` / `decodeBillDetail` / `decodeVotes` / `decodeVoteDetail`),
//      with inline fixtures shaped like the OData `$format=json` responses
//      (`{ "value": [...], "@odata.nextLink": "..." }` for a list, the bare
//      object for a single entity), probed against the real API on 2026-09-03;
//    • the lenient `TweedeKamerDate` parser;
//    • the `NetherlandsVotePosition` API-string mapping and the `NetherlandsVote`
//      / `NetherlandsBill` / `NetherlandsMember` derived properties.
//

import XCTest
@testable import Politica

final class TweedeKamerServiceTests: XCTestCase {

    // MARK: - Members (`GET /Persoon`)

    private let personenFixture = Data("""
    {
      "value": [
        {
          "Id": "209ce05e-66ee-4999-928c-00f152b40ead",
          "Nummer": 58699,
          "Roepnaam": "Ismail",
          "Voornamen": "Ismail",
          "Tussenvoegsel": "el",
          "Achternaam": "Abassi",
          "Geslacht": "man",
          "Woonplaats": "Utrecht",
          "FractieZetelPersoon": [
            {
              "Van": "2023-12-06T00:00:00+01:00",
              "TotEnMet": null,
              "FractieZetel": {
                "Fractie": { "Afkorting": "DENK", "NaamNL": "DENK", "DatumInactief": null }
              }
            }
          ]
        },
        {
          "Id": "1ee767b9-67f3-47e5-9e28-045da1c37b05",
          "Nummer": 48762,
          "Roepnaam": "Inge",
          "Tussenvoegsel": "van",
          "Achternaam": "Dijk",
          "Geslacht": "vrouw",
          "FractieZetelPersoon": [
            {
              "Van": "2021-03-31T00:00:00+02:00",
              "TotEnMet": "2023-12-05T00:00:00+01:00",
              "FractieZetel": { "Fractie": { "Afkorting": "CDA", "NaamNL": "Christen-Democratisch Appèl" } }
            },
            {
              "Van": "2023-12-06T00:00:00+01:00",
              "TotEnMet": null,
              "FractieZetel": { "Fractie": { "Afkorting": "CDA", "NaamNL": "Christen-Democratisch Appèl" } }
            }
          ]
        },
        {
          "Id": "no-active-seat",
          "Roepnaam": "Oud",
          "Achternaam": "Lid",
          "FractieZetelPersoon": [
            { "Van": "2017-03-23T00:00:00+01:00", "TotEnMet": "2021-03-30T00:00:00+02:00",
              "FractieZetel": { "Fractie": { "Afkorting": "VVD" } } }
          ]
        },
        { "Id": null, "Achternaam": "Geen Id" },
        { "Id": "blank-name", "FractieZetelPersoon": [ { "TotEnMet": null, "FractieZetel": { "Fractie": { "Afkorting": "SP" } } } ] }
      ],
      "@odata.nextLink": "https://gegevensmagazijn.tweedekamer.nl/OData/v4/2.0/Persoon?$skiptoken=x"
    }
    """.utf8)

    func testDecodesPersonenPage() {
        let members = TweedeKamerService.decodeMembers(personenFixture)
        // null-id, blank-name, and no-active-seat rows are all dropped.
        XCTAssertEqual(members.count, 2)

        guard let ismail = members.first(where: { $0.personID == "209ce05e-66ee-4999-928c-00f152b40ead" }) else {
            return XCTFail("expected Ismail el Abassi in the roster")
        }
        XCTAssertEqual(ismail.name, "Ismail el Abassi")
        XCTAssertEqual(ismail.party, "DENK")
        XCTAssertEqual(ismail.partyName, "DENK")
        XCTAssertEqual(ismail.personNumber, 58699)
        XCTAssertEqual(ismail.residence, "Utrecht")
        XCTAssertEqual(ismail.gender, "man")
        XCTAssertEqual(ismail.roleDescription, "Tweede Kamerlid · DENK")
        XCTAssertEqual(ismail.portraitURL?.absoluteString,
                       "https://gegevensmagazijn.tweedekamer.nl/OData/v4/2.0/Persoon/209ce05e-66ee-4999-928c-00f152b40ead/resource")
    }

    func testDecodeMembersPicksTheActiveSeatOnly() {
        let members = TweedeKamerService.decodeMembers(personenFixture)
        guard let inge = members.first(where: { $0.personID == "1ee767b9-67f3-47e5-9e28-045da1c37b05" }) else {
            return XCTFail("expected Inge van Dijk in the roster")
        }
        // Two seat rows; only the `TotEnMet == null` one counts.
        XCTAssertEqual(inge.name, "Inge van Dijk")
        XCTAssertEqual(inge.party, "CDA")
        XCTAssertEqual(inge.partyName, "Christen-Democratisch Appèl")
    }

    func testDecodeMembersReturnsEmptyOnGarbage() {
        XCTAssertTrue(TweedeKamerService.decodeMembers(Data("not json".utf8)).isEmpty)
    }

    // MARK: - Bills (`GET /Zaak`)

    private let zakenFixture = Data("""
    {
      "value": [
        {
          "Id": "6b6f765d-d7b3-4c94-908e-91c8245238b9",
          "Nummer": "2026Z17741",
          "Soort": "Wetgeving",
          "Titel": "Goedkeuring van het   Aanvullend Protocol\\n bij de Overeenkomst",
          "Citeertitel": null,
          "Status": "Vrijgegeven",
          "HuidigeBehandelstatus": null,
          "Vergaderjaar": "2025-2026",
          "GestartOp": "2026-09-02T00:00:00+02:00",
          "Afgedaan": false,
          "ZaakActor": [
            { "ActorNaam": "vaste commissie voor Buitenlandse Zaken", "Relatie": "Voortouwcommissie" },
            { "ActorNaam": "T.B.W. Berendsen", "Relatie": "Indiener" }
          ],
          "Kamerstukdossier": [ { "Nummer": 37006 } ]
        },
        {
          "Id": "8fbe208a-2cb9-4b8d-b204-a29cbac054d2",
          "Nummer": "2025Z09999",
          "Soort": "Wetgeving",
          "Titel": "",
          "Onderwerp": "Voorstel van wet van het lid Bushoff",
          "Citeertitel": "Wet inroepbevoegdheid ACM",
          "Afgedaan": true
        },
        { "Id": null, "Nummer": "2025Z00000" }
      ]
    }
    """.utf8)

    func testDecodesZakenPage() {
        let bills = TweedeKamerService.decodeBills(zakenFixture)
        // The null-id row is dropped.
        XCTAssertEqual(bills.count, 2)

        guard let wet = bills.first(where: { $0.zaakID == "6b6f765d-d7b3-4c94-908e-91c8245238b9" }) else {
            return XCTFail("expected 2026Z17741")
        }
        XCTAssertEqual(wet.number, "2026Z17741")
        // Whitespace/newlines in the title are collapsed.
        XCTAssertEqual(wet.title, "Goedkeuring van het Aanvullend Protocol bij de Overeenkomst")
        XCTAssertEqual(wet.dossierNumber, 37006)
        XCTAssertEqual(wet.designation, "Kamerstuk 37006")
        XCTAssertEqual(wet.parliamentaryYear, "2025-2026")
        XCTAssertEqual(wet.submitters, ["T.B.W. Berendsen"])
        XCTAssertFalse(wet.concluded)
        XCTAssertNotNil(wet.startedOn)
        XCTAssertEqual(wet.statusDescription, "Kamerstuk 37006 · Vrijgegeven")

        guard let initiatief = bills.first(where: { $0.zaakID == "8fbe208a-2cb9-4b8d-b204-a29cbac054d2" }) else {
            return XCTFail("expected 2025Z09999")
        }
        // Blank Titel → Onderwerp stands in; no dossier → the case number is the designation.
        XCTAssertEqual(initiatief.title, "Voorstel van wet van het lid Bushoff")
        XCTAssertEqual(initiatief.designation, "2025Z09999")
        XCTAssertEqual(initiatief.citationTitle, "Wet inroepbevoegdheid ACM")
        XCTAssertTrue(initiatief.concluded)
    }

    func testDecodesBillDetailFromBareEntity() {
        let json = Data("""
        {
          "Id": "6b6f765d-d7b3-4c94-908e-91c8245238b9",
          "Nummer": "2026Z17741",
          "Titel": "Goedkeuring van het Aanvullend Protocol",
          "HuidigeBehandelstatus": "Aangemeld voor plenaire behandeling",
          "Vergaderjaar": "2025-2026",
          "GestartOp": "2026-09-02T00:00:00+02:00",
          "Afgedaan": false,
          "ZaakActor": [ { "ActorNaam": "minister van Buitenlandse Zaken", "Relatie": "Indiener" } ],
          "Kamerstukdossier": [ { "Nummer": 37006 } ]
        }
        """.utf8)
        let bill = TweedeKamerService.decodeBillDetail(json)
        XCTAssertEqual(bill?.zaakID, "6b6f765d-d7b3-4c94-908e-91c8245238b9")
        XCTAssertEqual(bill?.handlingStatus, "Aangemeld voor plenaire behandeling")
        XCTAssertEqual(bill?.submitters, ["minister van Buitenlandse Zaken"])
        XCTAssertEqual(bill?.statusDescription, "Kamerstuk 37006 · Aangemeld voor plenaire behandeling")
    }

    func testDecodeBillDetailReturnsNilOnGarbageOrNoId() {
        XCTAssertNil(TweedeKamerService.decodeBillDetail(Data("not json".utf8)))
        XCTAssertNil(TweedeKamerService.decodeBillDetail(Data(#"{"Nummer":"2025Z1"}"#.utf8)))
    }

    // MARK: - Votes (`GET /Besluit` + `Stemming` expand)

    private let besluitenFixture = Data("""
    {
      "value": [
        {
          "Id": "579b2499-827e-4bb7-bcd2-e6b75b7ab501",
          "StemmingsSoort": "Met handopsteken",
          "BesluitSoort": "Stemmen - verworpen",
          "BesluitTekst": "Verworpen.",
          "GewijzigdOp": "2026-07-13T12:25:12.29+02:00",
          "Agendapunt": {
            "Activiteit": { "Datum": "2015-12-03T18:15:00+01:00", "Aanvangstijd": "2015-12-03T18:15:00+01:00", "Soort": "Stemmingen" }
          },
          "Stemming": [
            { "Soort": "Voor", "FractieGrootte": 12, "ActorNaam": "D66", "ActorFractie": "D66", "Vergissing": false, "Persoon_Id": null, "Fractie_Id": "f-d66" },
            { "Soort": "Tegen", "FractieGrootte": 40, "ActorNaam": "VVD", "ActorFractie": "VVD", "Vergissing": false, "Persoon_Id": null, "Fractie_Id": "f-vvd" },
            { "Soort": "Tegen", "FractieGrootte": 3, "ActorNaam": "SGP", "ActorFractie": "SGP", "Vergissing": true, "Persoon_Id": null, "Fractie_Id": "f-sgp" },
            { "Soort": "Niet deelgenomen", "FractieGrootte": 1, "ActorNaam": "Volt", "ActorFractie": "Volt", "Persoon_Id": null, "Fractie_Id": "f-volt" }
          ]
        },
        { "Id": "   ", "StemmingsSoort": "Hoofdelijk", "Stemming": [] }
      ]
    }
    """.utf8)

    func testDecodesBesluitenWithPartyBlocTally() throws {
        let votes = TweedeKamerService.decodeVotes(besluitenFixture)
        // The blank-id row is dropped.
        XCTAssertEqual(votes.count, 1)
        let vote = votes[0]
        XCTAssertEqual(vote.besluitID, "579b2499-827e-4bb7-bcd2-e6b75b7ab501")
        XCTAssertEqual(vote.subject, "Verworpen.")
        XCTAssertEqual(vote.voteKind, "Met handopsteken")
        XCTAssertEqual(vote.decision, "Stemmen - verworpen")
        // The `Vergissing: true` SGP row is excluded from the tally.
        XCTAssertEqual(vote.forSeats, 12)
        XCTAssertEqual(vote.againstSeats, 40)
        XCTAssertEqual(vote.fractieVotes.count, 3)
        XCTAssertFalse(vote.passed)
        XCTAssertEqual(vote.tallyDescription, "Voor 12 · Tegen 40")
        XCTAssertTrue(vote.memberVotes.isEmpty)

        // The vote date comes from `Agendapunt` → `Activiteit.Datum`
        // (2015-12-03), *not* the much later `Besluit.GewijzigdOp` row-touch
        // stamp (2026-07-13, from a bulk migration).
        let year = Calendar(identifier: .gregorian).component(.year, from: try XCTUnwrap(vote.date))
        XCTAssertEqual(year, 2015)
    }

    func testDecodeVoteFallsBackToGewijzigdOpWhenNoAgendaLink() throws {
        let json = Data("""
        {
          "Id": "no-agenda-1",
          "StemmingsSoort": "Met handopsteken",
          "BesluitTekst": "Aangenomen.",
          "GewijzigdOp": "2026-07-13T12:25:12.29+02:00",
          "Stemming": [
            { "Soort": "Voor", "FractieGrootte": 80, "ActorNaam": "X", "ActorFractie": "X", "Persoon_Id": null, "Fractie_Id": "f-x" }
          ]
        }
        """.utf8)
        let vote = TweedeKamerService.decodeVoteDetail(json)
        let year = Calendar(identifier: .gregorian).component(.year, from: try XCTUnwrap(vote?.date))
        XCTAssertEqual(year, 2026)
    }

    func testDecodesVoteDetailWithRollCallMembers() {
        let json = Data("""
        {
          "Id": "roll-call-1",
          "StemmingsSoort": "Hoofdelijk",
          "BesluitSoort": "Stemmen - aangenomen",
          "BesluitTekst": "Aangenomen.",
          "GewijzigdOp": "2026-02-11T15:00:00+01:00",
          "Stemming": [
            { "Soort": "Voor", "ActorNaam": "Lid A", "ActorFractie": "PvdD", "Persoon_Id": "p-a" },
            { "Soort": "Tegen", "ActorNaam": "Lid B", "ActorFractie": "BBB", "Persoon_Id": "p-b" },
            { "Soort": "Voor", "ActorNaam": "Lid C", "Persoon_Id": "p-c" },
            { "Soort": "???", "ActorNaam": "Lid D", "Persoon_Id": "p-d" }
          ]
        }
        """.utf8)
        let vote = TweedeKamerService.decodeVoteDetail(json)
        XCTAssertEqual(vote?.besluitID, "roll-call-1")
        // The unrecognised "???" row is dropped; 2 for, 1 against.
        XCTAssertEqual(vote?.memberVotes.count, 3)
        XCTAssertEqual(vote?.forSeats, 2)
        XCTAssertEqual(vote?.againstSeats, 1)
        XCTAssertTrue(vote?.fractieVotes.isEmpty ?? false)
        XCTAssertTrue(vote?.passed ?? false)
        XCTAssertEqual(vote?.memberVotes.first(where: { $0.name == "Lid A" })?.party, "PvdD")
    }

    func testDecodeVoteDetailReturnsNilOnGarbage() {
        XCTAssertNil(TweedeKamerService.decodeVoteDetail(Data("not json".utf8)))
        XCTAssertNil(TweedeKamerService.decodeVoteDetail(Data(#"{"StemmingsSoort":"Hoofdelijk"}"#.utf8)))
    }

    // MARK: - NetherlandsVotePosition

    func testVotePositionAPIValueMapping() {
        XCTAssertEqual(NetherlandsVotePosition(apiValue: " VOOR "), .inFavour)
        XCTAssertEqual(NetherlandsVotePosition(apiValue: "Tegen"), .against)
        XCTAssertEqual(NetherlandsVotePosition(apiValue: "Niet deelgenomen"), .notParticipating)
        XCTAssertNil(NetherlandsVotePosition(apiValue: nil))
        XCTAssertNil(NetherlandsVotePosition(apiValue: "misschien"))
    }

    func testVotePassedFallsBackToTallyWhenNoDecision() {
        let byTally = NetherlandsVote(besluitID: "b", subject: "Stemming", forSeats: 82, againstSeats: 68)
        XCTAssertTrue(byTally.passed)
        let bySubject = NetherlandsVote(besluitID: "b", subject: "Verworpen.", forSeats: 10, againstSeats: 90)
        XCTAssertFalse(bySubject.passed)
    }

    // MARK: - TweedeKamerDate

    func testDateParsesOffsetFractionAndBareDay() {
        XCTAssertNotNil(TweedeKamerDate.parse("2026-09-02T00:00:00+02:00"))
        XCTAssertNotNil(TweedeKamerDate.parse("2026-09-03T20:18:14.9546733Z"))
        XCTAssertNotNil(TweedeKamerDate.parse("1983-02-27"))
    }

    func testDateReturnsNilForEmptyAndGarbage() {
        XCTAssertNil(TweedeKamerDate.parse(nil))
        XCTAssertNil(TweedeKamerDate.parse(""))
        XCTAssertNil(TweedeKamerDate.parse("not a date"))
    }

    // MARK: - Errors

    func testServiceErrorsAreUserFacing() {
        XCTAssertFalse((TweedeKamerService.ServiceError.badURL.errorDescription ?? "").isEmpty)
        XCTAssertFalse((TweedeKamerService.ServiceError.badResponse(500).errorDescription ?? "").isEmpty)
        XCTAssertFalse((TweedeKamerService.ServiceError.decodeFailed.errorDescription ?? "").isEmpty)
    }
}
