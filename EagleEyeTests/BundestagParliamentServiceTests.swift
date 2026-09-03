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
//      `decodeBills` / `decodeBillDetail`), with inline fixtures shaped like
//      real DIP responses (verified live 2026-09-03, Wahlperiode 21): `/person`
//      keeps `funktion` / `fraktion` as top-level string arrays with the
//      current-term data — `person_roles` carries only stale historical roles
//      and is ignored — and publishes no Wahlkreis number or MdB Bundesland,
//      only a sparse `wahlkreiszusatz` place-name; `/vorgang` marks a process
//      enacted with a `verkuendung` array.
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

    /// Shaped like the live DIP `/person` envelope: `funktion` / `fraktion` are
    /// top-level string arrays holding the current-term data; `person_roles`
    /// carries only stale historical roles and must be ignored. The second
    /// document is a federal minister with no "MdB" `funktion` and must be
    /// dropped; the third is a Landesliste MdB with no `wahlkreiszusatz` whose
    /// name comes from the `titel` fallback.
    private let personFixture = Data("""
    {
      "numFound": 3,
      "documents": [
        {
          "id": "7213",
          "funktion": ["MdB"],
          "fraktion": ["SPD"],
          "vorname": "Hubertus",
          "nachname": "Heil",
          "wahlkreiszusatz": "Peine",
          "titel": "Hubertus Heil, MdB, SPD",
          "wahlperiode": [16, 20, 21],
          "aktualisiert": "2026-06-01T09:00:00+02:00",
          "person_roles": [
            { "fraktion": "fraktionslos", "nachname": "Heil", "vorname": "Hubertus",
              "wahlperiode_nummer": [16] }
          ]
        },
        {
          "id": "9001",
          "funktion": ["Bundesmin."],
          "bundesland": ["Bayern"],
          "vorname": "Anna",
          "nachname": "Beispiel",
          "titel": "Anna Beispiel, Bundesmin.",
          "person_roles": [
            { "funktionszusatz": "Bundesministerin des Auswärtigen", "bundesland": "Bayern" }
          ]
        },
        {
          "id": "4500",
          "funktion": ["MdB"],
          "fraktion": ["BÜNDNIS 90/DIE GRÜNEN"],
          "titel": "Petra Musterfrau, MdB, BÜNDNIS 90/DIE GRÜNEN",
          "wahlperiode": [21]
        }
      ],
      "cursor": "AoIIP4AAACg="
    }
    """.utf8)

    func testDecodesPersonPage() {
        let members = BundestagParliamentService.decodeMembers(personFixture, wahlperiode: 21)
        XCTAssertEqual(members.count, 2)

        guard let heil = members.first(where: { $0.dipID == "7213" }) else {
            return XCTFail("expected Heil in the roster")
        }
        XCTAssertEqual(heil.name, "Hubertus Heil")
        // Fraktion comes from the top-level array, not the stale person_roles row.
        XCTAssertEqual(heil.fraktion, "SPD")
        // DIP's `/person` publishes no Bundesland for MdBs.
        XCTAssertNil(heil.bundesland)
        // The sparse `wahlkreiszusatz` place-name surfaces as `wahlkreis`.
        XCTAssertEqual(heil.wahlkreis, "Peine")
        XCTAssertTrue(heil.hasKnownWahlkreis)
        XCTAssertEqual(heil.wahlperiode, 21)
    }

    func testDecodeMembersDropsNonMdBAndFallsBackNameAndWahlkreis() {
        let members = BundestagParliamentService.decodeMembers(personFixture, wahlperiode: 21)
        // The minister row (funktion: ["Bundesmin."], no "MdB") is gone.
        XCTAssertNil(members.first(where: { $0.dipID == "9001" }))

        guard let listMember = members.first(where: { $0.dipID == "4500" }) else {
            return XCTFail("expected the Landesliste member")
        }
        // Name assembled from the leading "Vorname Nachname" of the `titel`.
        XCTAssertEqual(listMember.name, "Petra Musterfrau")
        XCTAssertEqual(listMember.fraktion, "BÜNDNIS 90/DIE GRÜNEN")
        // No `wahlkreiszusatz` → no Wahlkreis on record.
        XCTAssertNil(listMember.wahlkreis)
        XCTAssertFalse(listMember.hasKnownWahlkreis)
    }

    func testDecodeMembersAssemblesNameWithNamenszusatzAndFallsBackFraktion() {
        let fixture = Data("""
        {
          "documents": [
            {
              "id": "6100",
              "funktion": ["MdB"],
              "vorname": "Joana",
              "namenszusatz": "de",
              "nachname": "Silva",
              "titel": "Joana de Silva, MdB"
            }
          ]
        }
        """.utf8)
        let members = BundestagParliamentService.decodeMembers(fixture, wahlperiode: 21)
        XCTAssertEqual(members.count, 1)
        XCTAssertEqual(members.first?.name, "Joana de Silva")
        // No top-level `fraktion` array → "Fraktionslos" rather than a dropped row.
        XCTAssertEqual(members.first?.fraktion, "Fraktionslos")
    }

    func testDecodeMembersReturnsEmptyOnGarbage() {
        XCTAssertTrue(BundestagParliamentService.decodeMembers(Data("not json".utf8), wahlperiode: 21).isEmpty)
    }

    func testNormalizeWahlkreisFoldsCaseDiacriticsDashesAndSpacing() {
        XCTAssertEqual(
            BundestagParliamentService.normalizeWahlkreis("Altötting"),
            BundestagParliamentService.normalizeWahlkreis("  altotting ")
        )
        XCTAssertEqual(
            BundestagParliamentService.normalizeWahlkreis("Berlin-Mitte"),
            BundestagParliamentService.normalizeWahlkreis("berlin mitte")
        )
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
