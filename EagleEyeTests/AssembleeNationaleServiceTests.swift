//
//  AssembleeNationaleServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `AssembleeNationaleService` that don't need a live
//  network fixture:
//
//    • the `/deputes/enmandat/json`, `/{slug}/json`,
//      `/{legislature}/dossiers/date/json`, `/{legislature}/dossier/{id}/json`,
//      and `/{legislature}/scrutins/json` decode seams (`decodeMembers` /
//      `decodeMemberDetail` / `decodeBills` / `decodeBillDetail` /
//      `decodeVotes` / `decodeVoteDetail`), with inline fixtures reconciled
//      against live `nosdeputes.fr` responses on 2026-09-04 (see the
//      "Live-verified" note atop `AssembleeNationaleService.swift`);
//    • the lenient `ANDate` parser;
//    • the `FranceVotePosition` API-string mapping and the `FranceMember` /
//      `FranceBill` / `FranceVote` derived properties.
//
//  The `/{legislature}/scrutin/{numero}/json` per-deputy roll shape (used by
//  `decodeVoteDetail`'s `votes` buckets) could not be reconciled against a live
//  response — that endpoint returned HTTP 500 for every numero tried during
//  verification — so its fixture below stays the original scaffold's
//  best-effort guess, not a confirmed shape.
//

import XCTest
@testable import Politica

final class AssembleeNationaleServiceTests: XCTestCase {

    // MARK: - Members (`GET /deputes/enmandat/json`)

    private let deputesFixture = Data("""
    {
      "deputes": [
        {
          "depute": {
            "id": 1,
            "nom": "Thibault Bazin",
            "nom_de_famille": "Bazin",
            "prenom": "Thibault",
            "sexe": "H",
            "date_naissance": "1984-10-27",
            "num_deptmt": "54",
            "nom_circo": "Meurthe-et-Moselle",
            "num_circo": 4,
            "groupe_sigle": "LR",
            "parti_ratt_financier": "Les Républicains",
            "profession": "Autre cadre (secteur privé)",
            "slug": "thibault-bazin"
          }
        },
        {
          "depute": {
            "id": "2",
            "nom": "Yaël Braun-Pivet",
            "sexe": "F",
            "groupe_sigle": "RE",
            "slug": "yael-braun-pivet"
          }
        },
        { "depute": { "id": 3, "nom": "Sans Groupe", "slug": "sans-groupe" } }
      ]
    }
    """.utf8)

    func testDecodesDeputesEnmandat() {
        let members = AssembleeNationaleService.decodeMembers(deputesFixture)
        // The row with no groupe_sigle is dropped.
        XCTAssertEqual(members.count, 2)

        guard let bazin = members.first(where: { $0.personID == "1" }) else {
            return XCTFail("expected Thibault Bazin")
        }
        XCTAssertEqual(bazin.name, "Thibault Bazin")
        XCTAssertEqual(bazin.party, "LR")
        XCTAssertEqual(bazin.financialParty, "Les Républicains")
        XCTAssertEqual(bazin.departmentCode, "54")
        XCTAssertEqual(bazin.circonscriptionNumber, 4)
        XCTAssertEqual(bazin.constituency, "Meurthe-et-Moselle (4e circonscription)")
        XCTAssertEqual(bazin.birthYear, 1984)
        XCTAssertEqual(bazin.gender, "H")
        XCTAssertEqual(bazin.roleDescription, "Député · LR")
        XCTAssertEqual(bazin.slug, "thibault-bazin")
        // The list endpoint carries no nested `groupe` object — only detail does.
        XCTAssertNil(bazin.partyName)

        guard let braunPivet = members.first(where: { $0.personID == "2" }) else {
            return XCTFail("expected Yaël Braun-Pivet")
        }
        XCTAssertEqual(braunPivet.roleDescription, "Députée · RE")
    }

    func testDecodeMembersHandlesBareObjectInsteadOfArray() {
        let json = Data("""
        { "deputes": { "depute": { "id": 9, "nom": "Solo", "slug": "solo", "groupe_sigle": "NI" } } }
        """.utf8)
        let members = AssembleeNationaleService.decodeMembers(json)
        XCTAssertEqual(members.count, 1)
        XCTAssertEqual(members.first?.name, "Solo")
    }

    func testDecodeMembersReturnsEmptyOnGarbage() {
        XCTAssertTrue(AssembleeNationaleService.decodeMembers(Data("not json".utf8)).isEmpty)
    }

    // MARK: - Member detail (`GET /{slug}/json`)

    func testDecodesMemberDetailWithNestedGroupe() {
        // The detail endpoint's `groupe` is `{ organisme, fonction,
        // debut_fonction }` — the group's full name and the member's role in
        // it — not `{ nom, acronyme }` as the original scaffold assumed.
        let json = Data("""
        {
          "depute": {
            "id": 1,
            "nom": "Thibault Bazin",
            "slug": "thibault-bazin",
            "groupe_sigle": "LR",
            "groupe": { "organisme": "Les Républicains", "fonction": "membre", "debut_fonction": "2022-06-29" }
          }
        }
        """.utf8)
        let member = AssembleeNationaleService.decodeMemberDetail(json)
        XCTAssertEqual(member?.party, "LR")
        XCTAssertEqual(member?.partyName, "Les Républicains")
    }

    func testDecodeMemberDetailReturnsNilOnGarbage() {
        XCTAssertNil(AssembleeNationaleService.decodeMemberDetail(Data("not json".utf8)))
    }

    // MARK: - Bills (`GET /{legislature}/dossiers/date/json`)

    private let sectionsFixture = Data("""
    {
      "sections": [
        {
          "section": {
            "id": 5945,
            "id_dossier_institution": "accompagnement_malades_fin_vie",
            "titre": "Accompagnement   des malades et de la fin de vie",
            "min_date": "2024-05-27",
            "max_date": "2024-06-07",
            "nb_interventions": 3528,
            "url_institution": "https://www.assemblee-nationale.fr/16/dossiers/accompagnement_malades_fin_vie.asp"
          }
        },
        {
          "section": {
            "id": 6001,
            "titre": "Sans identifiant institution",
            "max_date": "2024-01-10"
          }
        },
        { "section": { "titre": "Sans id" } }
      ]
    }
    """.utf8)

    func testDecodesDossiersSections() {
        let bills = AssembleeNationaleService.decodeBills(sectionsFixture, legislature: "16")
        // The row with no id / id_dossier_institution is dropped.
        XCTAssertEqual(bills.count, 2)

        guard let finDeVie = bills.first(where: { $0.dossierID == "accompagnement_malades_fin_vie" }) else {
            return XCTFail("expected the fin-de-vie dossier")
        }
        // Whitespace runs in the title are collapsed.
        XCTAssertEqual(finDeVie.title, "Accompagnement des malades et de la fin de vie")
        XCTAssertEqual(finDeVie.legislature, "16")
        XCTAssertNotNil(finDeVie.lastUpdated)
        XCTAssertEqual(finDeVie.publicURL?.absoluteString,
                       "https://www.assemblee-nationale.fr/16/dossiers/accompagnement_malades_fin_vie.asp")
        // No document-type / status / summary fields exist on this endpoint.
        XCTAssertNil(finDeVie.documentType)
        XCTAssertNil(finDeVie.status)
        XCTAssertNil(finDeVie.summary)

        guard let noSlug = bills.first(where: { $0.dossierID == "6001" }) else {
            return XCTFail("expected the numeric-id-only dossier")
        }
        XCTAssertEqual(noSlug.title, "Sans identifiant institution")
        // No `url_institution` on this row falls back to the nosdeputes.fr page.
        XCTAssertEqual(noSlug.publicURL?.absoluteString, "https://www.nosdeputes.fr/dossier/6001")
    }

    func testRecentBillsSortsByMaxDateInDecodeSeamOrder() {
        let bills = AssembleeNationaleService.decodeBills(sectionsFixture, legislature: "16")
        XCTAssertEqual(bills.map(\.dossierID), ["accompagnement_malades_fin_vie", "6001"])
        XCTAssertGreaterThan(bills[0].lastUpdated ?? .distantPast, bills[1].lastUpdated ?? .distantPast)
    }

    func testDecodesDossierDetailFromWrapperKey() {
        let json = Data("""
        { "section": { "id_dossier_institution": "transparence_vie_publique_pjl", "titre": "Transparence" } }
        """.utf8)
        let bill = AssembleeNationaleService.decodeBillDetail(json, legislature: "15")
        XCTAssertEqual(bill?.dossierID, "transparence_vie_publique_pjl")
        XCTAssertEqual(bill?.legislature, "15")
    }

    func testDecodeBillDetailReturnsNilOnGarbage() {
        XCTAssertNil(AssembleeNationaleService.decodeBillDetail(Data("not json".utf8)))
        XCTAssertNil(AssembleeNationaleService.decodeBillDetail(Data(#"{"titre":"x"}"#.utf8)))
    }

    // MARK: - Votes (`GET /{legislature}/scrutins/json`)

    private let scrutinsFixture = Data("""
    {
      "scrutins": [
        {
          "scrutin": {
            "numero": "1",
            "date": "2022-07-11",
            "titre": "la motion de censure déposée en application de l'article 49, alinéa 2",
            "sort": "rejeté",
            "type": "solennel",
            "demandeurs": [ { "demandeur": "Conférence des Présidents" } ],
            "nombre_pours": "146",
            "nombre_contres": "0",
            "nombre_abstentions": "0"
          }
        },
        {
          "scrutin": {
            "numero": 2,
            "date": "2024-06-07",
            "titre": "l'amendement n° 518",
            "sort": "adopté",
            "type": "ordinaire",
            "demandeurs": [
              { "demandeur": "Présidente du groupe LFI" },
              { "demandeur": "Président du groupe SOC" }
            ],
            "nombre_pours": "289",
            "nombre_contres": "245",
            "nombre_abstentions": "12"
          }
        },
        { "scrutin": { "titre": "Sans numero" } }
      ]
    }
    """.utf8)

    func testDecodesScrutins() {
        let votes = AssembleeNationaleService.decodeVotes(scrutinsFixture)
        // The row with no numero is dropped.
        XCTAssertEqual(votes.count, 2)

        guard let censure = votes.first(where: { $0.voteID == "1" }) else {
            return XCTFail("expected scrutin 1")
        }
        // The API's own wording is authoritative for `adopted` — a "rejeté"
        // motion de censure needs an absolute majority, not just more "pour"
        // than "contre", so `adopted` reads false even though `passed`'s
        // simple tally comparison (146 pour vs. 0 contre) reads true. That
        // `passed`/`adopted` split is existing `FranceVote` behavior, not
        // something this fixture is asserting is ideal.
        XCTAssertFalse(censure.adopted)
        XCTAssertTrue(censure.passed)
        XCTAssertEqual(censure.forVotes, 146)
        XCTAssertEqual(censure.requestedBy, "Conférence des Présidents")
        XCTAssertEqual(censure.voteType, "solennel")
        // The endpoint reports no aggregate non-voter count.
        XCTAssertEqual(censure.nonVotingVotes, 0)
        XCTAssertNotNil(censure.date)
        XCTAssertTrue(censure.memberVotes.isEmpty)

        guard let amendement = votes.first(where: { $0.voteID == "2" }) else {
            return XCTFail("expected scrutin 2")
        }
        XCTAssertTrue(amendement.adopted)
        XCTAssertTrue(amendement.passed)
        XCTAssertEqual(amendement.abstainVotes, 12)
        // Multiple `demandeurs` join into one string.
        XCTAssertEqual(amendement.requestedBy, "Présidente du groupe LFI, Président du groupe SOC")
        XCTAssertEqual(amendement.tallyDescription, "Pour 289 · Contre 245")
    }

    // MARK: - Vote detail (`GET /{legislature}/scrutin/{numero}/json`)
    //
    // The live detail endpoint 500s for every numero tried; this fixture is the
    // unverified best-effort shape carried over from the original scaffold.

    func testDecodesScrutinDetailRoll() {
        let json = Data("""
        {
          "scrutin": {
            "numero": "42",
            "date": "2024-06-07",
            "titre": "Un scrutin",
            "sort": "adopté",
            "type": "ordinaire",
            "demandeurs": [ { "demandeur": "Groupe Test" } ],
            "votes": {
              "pour": { "nombre": "2", "deputes": [
                { "depute": { "id": 1, "nom": "Pour Un", "slug": "pour-un", "groupe_sigle": "RE" } },
                { "depute": { "id": 2, "nom": "Pour Deux", "slug": "pour-deux", "groupe_sigle": "RE" } }
              ] },
              "contre": { "nombre": "1", "deputes": [
                { "depute": { "id": 3, "nom": "Contre Un", "slug": "contre-un", "groupe_sigle": "LR" } }
              ] }
            }
          }
        }
        """.utf8)
        let vote = AssembleeNationaleService.decodeVoteDetail(json, numero: "unused")
        XCTAssertEqual(vote?.voteID, "42")
        XCTAssertEqual(vote?.memberVotes.count, 3)
        XCTAssertEqual(vote?.forVotes, 2)
        XCTAssertEqual(vote?.againstVotes, 1)
        XCTAssertEqual(vote?.requestedBy, "Groupe Test")
        XCTAssertEqual(vote?.memberVotes.first(where: { $0.name == "Pour Un" })?.party, "RE")
    }

    func testDecodeVoteDetailReturnsNilOnGarbage() {
        XCTAssertNil(AssembleeNationaleService.decodeVoteDetail(Data("not json".utf8), numero: "x"))
    }

    // MARK: - FranceVotePosition

    func testVotePositionAPIValueMapping() {
        XCTAssertEqual(FranceVotePosition(apiValue: " Pour "), .pour)
        XCTAssertEqual(FranceVotePosition(apiValue: "Contre"), .contre)
        XCTAssertEqual(FranceVotePosition(apiValue: "abstention"), .abstention)
        XCTAssertEqual(FranceVotePosition(apiValue: "non-votant"), .nonvotant)
        XCTAssertEqual(FranceVotePosition(apiValue: "absent"), .nonvotant)
        XCTAssertNil(FranceVotePosition(apiValue: nil))
        XCTAssertNil(FranceVotePosition(apiValue: "peut-être"))
    }

    // MARK: - ANDate

    func testDateParsesBareDayAndFrenchAndISO() {
        XCTAssertNotNil(ANDate.parse("2024-06-07"))
        XCTAssertNotNil(ANDate.parse("07/06/2024"))
        XCTAssertNotNil(ANDate.parse("2024-06-07T12:00:00"))
    }

    func testDateReturnsNilForEmptyAndGarbage() {
        XCTAssertNil(ANDate.parse(nil))
        XCTAssertNil(ANDate.parse(""))
        XCTAssertNil(ANDate.parse("pas une date"))
    }

    // MARK: - member(forConstituency:) label parsing

    func testParseConstituencyLabelHandlesBundleAndAPIPunctuation() {
        // The map bundle's "Ain – 4ème circonscription" vs. the API's
        // "Ain (4e circonscription)" — different punctuation and ordinal
        // spelling around the same département + number.
        let fromBundle = AssembleeNationaleService.parseConstituencyLabel("Ain – 4ème circonscription")
        XCTAssertEqual(fromBundle?.department, "Ain")
        XCTAssertEqual(fromBundle?.number, 4)

        let fromAPI = AssembleeNationaleService.parseConstituencyLabel("Ain (4e circonscription)")
        XCTAssertEqual(fromAPI?.department, "Ain")
        XCTAssertEqual(fromAPI?.number, 4)
    }

    func testParseConstituencyLabelHandlesHyphenatedDepartmentAndFirstOrdinal() {
        let label = AssembleeNationaleService.parseConstituencyLabel("Corse-du-Sud – 1ère circonscription")
        XCTAssertEqual(label?.department, "Corse-du-Sud")
        XCTAssertEqual(label?.number, 1)
    }

    func testParseConstituencyLabelReturnsNilWithoutANumber() {
        // The one bundle entry with no circonscription number in its label.
        XCTAssertNil(AssembleeNationaleService.parseConstituencyLabel("Saint-Pierre-et-Miquelon – Saint-Pierre-et-Miquelon"))
        XCTAssertNil(AssembleeNationaleService.parseConstituencyLabel(""))
    }

    // MARK: - Errors

    func testServiceErrorsAreUserFacing() {
        XCTAssertFalse((AssembleeNationaleService.ServiceError.badURL.errorDescription ?? "").isEmpty)
        XCTAssertFalse((AssembleeNationaleService.ServiceError.badResponse(500).errorDescription ?? "").isEmpty)
        XCTAssertFalse((AssembleeNationaleService.ServiceError.decodeFailed.errorDescription ?? "").isEmpty)
    }
}
