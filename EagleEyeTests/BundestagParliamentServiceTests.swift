//
//  BundestagParliamentServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `BundestagParliamentService` that don't need a live
//  network fixture:
//
//    • the "no per-member roll-call source" contract — `recentVotes(...)`
//      throws `.votesSourceUnavailable` (see `GermanyVote.swift` for why DIP
//      exposes no per-member Bundestag vote breakdown);
//    • the lenient `BundestagDate` parser;
//    • the DIP `/person` and `/vorgang` decode seams (`decodeMembers` /
//      `decodeBills` / `decodeBillDetail`), with inline fixtures shaped like the
//      DIP API's documented `{ numFound, documents: [...], cursor }` envelope
//      (snake_case `person_roles` / `wahlkreis_nummer`, a `verkuendung` array
//      that marks a process enacted). The DIP shapes were modelled from the
//      published API docs and still need a real-response pass by a human with a
//      key.
//

import XCTest
@testable import Politica

final class BundestagParliamentServiceTests: XCTestCase {

    // MARK: - Roll-call votes: no per-member source

    func testRecentVotesThrowsVotesSourceUnavailable() async {
        let service = BundestagParliamentService()
        do {
            _ = try await service.recentVotes()
            XCTFail("recentVotes() should throw: DIP exposes no per-member vote breakdown")
        } catch BundestagParliamentService.ServiceError.votesSourceUnavailable {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testVotesSourceUnavailableHasUserFacingMessage() {
        XCTAssertFalse(
            (BundestagParliamentService.ServiceError.votesSourceUnavailable.errorDescription ?? "").isEmpty
        )
    }

    func testMissingKeyMessageIsUserFacing() {
        XCTAssertFalse(
            (BundestagParliamentService.ServiceError.missingAPIKey.errorDescription ?? "").isEmpty
        )
    }

    // MARK: - Members (`GET /api/v1/person`)

    /// Shaped like the DIP `/person` envelope: a `documents` array of persons,
    /// each with a `person_roles` list. The second document is a minister with
    /// no MdB role and must be dropped; the third assembles its name from the
    /// "Nachname, Vorname" `titel` fallback.
    private let personFixture = Data("""
    {
      "numFound": 3,
      "documents": [
        {
          "id": "7213",
          "vorname": "Friedrich",
          "nachname": "Merz",
          "titel": "Merz, Friedrich",
          "wahlperiode": [12, 20, 21],
          "aktualisiert": "2025-06-01T09:00:00+02:00",
          "person_roles": [
            { "funktion": "MdB", "fraktion": "CDU/CSU", "bundesland": "Nordrhein-Westfalen",
              "wahlkreis_nummer": [146], "wahlperiode_nummer": [21] }
          ]
        },
        {
          "id": "9001",
          "vorname": "Anna",
          "nachname": "Beispiel",
          "titel": "Beispiel, Anna",
          "person_roles": [
            { "funktion": "Bundesministerin", "ressort_titel": "Auswärtiges Amt" }
          ]
        },
        {
          "id": "4500",
          "titel": "Musterfrau, Petra",
          "person_roles": [
            { "funktion": "MdB", "wahlperiode_nummer": [21] }
          ]
        }
      ],
      "cursor": "AoIIP4AAACg="
    }
    """.utf8)

    func testDecodesPersonPage() {
        let members = BundestagParliamentService.decodeMembers(personFixture, wahlperiode: 21)
        XCTAssertEqual(members.count, 2)

        guard let merz = members.first(where: { $0.dipID == "7213" }) else {
            return XCTFail("expected Merz in the roster")
        }
        XCTAssertEqual(merz.name, "Friedrich Merz")
        XCTAssertEqual(merz.fraktion, "CDU/CSU")
        XCTAssertEqual(merz.bundesland, "Nordrhein-Westfalen")
        XCTAssertEqual(merz.wahlkreisNummer, 146)
        XCTAssertTrue(merz.hasDirectMandate)
        XCTAssertEqual(merz.wahlperiode, 21)
    }

    func testDecodeMembersDropsNonMdBAndFallsBackFraktionAndName() {
        let members = BundestagParliamentService.decodeMembers(personFixture, wahlperiode: 21)
        // The minister row is gone.
        XCTAssertNil(members.first(where: { $0.dipID == "9001" }))

        guard let listMember = members.first(where: { $0.dipID == "4500" }) else {
            return XCTFail("expected the Landesliste member")
        }
        // Name assembled from the "Nachname, Vorname" titel fallback.
        XCTAssertEqual(listMember.name, "Petra Musterfrau")
        // No fraktion on the role → "Fraktionslos" rather than a dropped row.
        XCTAssertEqual(listMember.fraktion, "Fraktionslos")
        // No Wahlkreis → not a direct mandate.
        XCTAssertNil(listMember.wahlkreisNummer)
        XCTAssertFalse(listMember.hasDirectMandate)
    }

    func testDecodeMembersReturnsEmptyOnGarbage() {
        XCTAssertTrue(BundestagParliamentService.decodeMembers(Data("not json".utf8), wahlperiode: 21).isEmpty)
    }

    // MARK: - Bills (`GET /api/v1/vorgang`)

    private let vorgangListFixture = Data("""
    {
      "numFound": 2,
      "documents": [
        {
          "id": "296136",
          "titel": "Gesetz zur Änderung des Klimaschutzgesetzes",
          "abstract": "Verschärfung der Sektorziele und jährliche Überprüfung.",
          "beratungsstand": "Überwiesen",
          "vorgangstyp": "Gesetzgebung",
          "initiative": ["Bundesregierung"],
          "sachgebiet": ["Umwelt", "Recht"],
          "wahlperiode": 21,
          "datum": "2025-05-12",
          "aktualisiert": "2025-06-01T09:00:00+02:00"
        },
        {
          "id": "295000",
          "titel": "Gesetz zur Reform des Wahlrechts",
          "beratungsstand": "Verkündet",
          "vorgangstyp": "Gesetzgebung",
          "initiative": ["Fraktion SPD", "Fraktion BÜNDNIS 90/DIE GRÜNEN"],
          "wahlperiode": 21,
          "datum": "2025-02-20",
          "aktualisiert": "2025-04-10T14:30:00+02:00",
          "verkuendung": [
            { "verkuendungsdatum": "2025-04-01", "fundstelle": "BGBl. 2025 I Nr. 90" }
          ]
        },
        { "id": "1", "titel": "" }
      ],
      "cursor": "AoJwhZ4="
    }
    """.utf8)

    func testDecodesVorgangListPage() {
        let bills = BundestagParliamentService.decodeBills(vorgangListFixture)
        // The empty-title row is dropped.
        XCTAssertEqual(bills.count, 2)

        guard let klima = bills.first(where: { $0.dipID == "296136" }) else {
            return XCTFail("expected the Klimaschutzgesetz process")
        }
        XCTAssertEqual(klima.title, "Gesetz zur Änderung des Klimaschutzgesetzes")
        XCTAssertEqual(klima.summary, "Verschärfung der Sektorziele und jährliche Überprüfung.")
        XCTAssertEqual(klima.beratungsstand, "Überwiesen")
        XCTAssertEqual(klima.initiative, "Bundesregierung")
        XCTAssertEqual(klima.sachgebiete, ["Umwelt", "Recht"])
        XCTAssertEqual(klima.wahlperiode, 21)
        XCTAssertFalse(klima.isEnacted)
        XCTAssertNotNil(klima.date)
        XCTAssertNotNil(klima.lastUpdated)
        XCTAssertEqual(klima.statusDescription, "Bundesregierung · Überwiesen")

        guard let wahlrecht = bills.first(where: { $0.dipID == "295000" }) else {
            return XCTFail("expected the Wahlrecht process")
        }
        // A verkuendung record marks the process enacted.
        XCTAssertTrue(wahlrecht.isEnacted)
        XCTAssertEqual(wahlrecht.initiative, "Fraktion SPD, Fraktion BÜNDNIS 90/DIE GRÜNEN")
        // No abstract → no summary rather than an empty string.
        XCTAssertNil(wahlrecht.summary)
        XCTAssertEqual(wahlrecht.statusDescription, "Verkündet")
    }

    func testDecodesBillDetailSingleObject() {
        let json = Data("""
        {
          "id": "296136",
          "titel": "Gesetz zur Änderung des Klimaschutzgesetzes",
          "abstract": "Langtext.",
          "beratungsstand": "2. Beratung",
          "vorgangstyp": "Gesetzgebung",
          "wahlperiode": 21
        }
        """.utf8)
        let bill = BundestagParliamentService.decodeBillDetail(json)
        XCTAssertEqual(bill?.dipID, "296136")
        XCTAssertEqual(bill?.summary, "Langtext.")
        XCTAssertEqual(bill?.beratungsstand, "2. Beratung")
        XCTAssertEqual(bill?.publicURL?.absoluteString, "https://dip.bundestag.de/vorgang/296136")
    }

    func testDecodeBillDetailReturnsNilOnGarbageOrNoTitle() {
        XCTAssertNil(BundestagParliamentService.decodeBillDetail(Data("not json".utf8)))
        XCTAssertNil(BundestagParliamentService.decodeBillDetail(Data(#"{"id":"5"}"#.utf8)))
    }

    func testDecodeBillsReturnsEmptyOnGarbage() {
        XCTAssertTrue(BundestagParliamentService.decodeBills(Data("not json".utf8)).isEmpty)
    }

    // MARK: - BundestagDate

    func testParsesOffsetTimestamp() {
        XCTAssertNotNil(BundestagDate.parse("2025-06-01T09:00:00+02:00"))
    }

    func testParsesBareDate() {
        XCTAssertNotNil(BundestagDate.parse("2025-05-12"))
    }

    func testReturnsNilForEmptyAndGarbage() {
        XCTAssertNil(BundestagDate.parse(nil))
        XCTAssertNil(BundestagDate.parse(""))
        XCTAssertNil(BundestagDate.parse("not a date"))
        XCTAssertNil(BundestagDate.parse("12. Mai 2025"))
    }

    // MARK: - GermanyVote model

    func testGermanyVotePassedDerivesFromTallyWhenNoOutcome() {
        let carried = GermanyVote(voteID: "v1", subject: "Test", yesCount: 402, noCount: 201, abstainCount: 5)
        XCTAssertTrue(carried.passed)
        let lost = GermanyVote(voteID: "v2", subject: "Test", outcome: "abgelehnt", yesCount: 100, noCount: 300)
        XCTAssertFalse(lost.passed)
        XCTAssertEqual(carried.tallyDescription, "Ja 402 · Nein 201 · Enthalten 5")
    }
}
