//
//  BrazilCongressServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `BrazilCongressService` that don't need a live network
//  fixture:
//
//    • the `/deputados`, `/proposicoes`, `/votacoes`, and `/votacoes/{id}/votos`
//      decode seams (`decodeMembers` / `decodeBills` / `decodeBillDetail` /
//      `decodeVotes` / `decodeVoteMembers`), with inline fixtures shaped like the
//      documented Dados Abertos responses (`{ "dados": [...], "links": [...] }`);
//    • the lenient `CamaraDate` parser;
//    • the `BrazilVotePosition` API-string mapping and the `BrazilVote` /
//      `BrazilBill` / `BrazilMember` derived properties.
//
//  The fixtures below are shaped to match responses live-verified against the
//  Dados Abertos API on 2026-09-03: `/deputados` is the bare current roster (no
//  `idLegislatura` filter), `/votacoes` carries no `descricaoResultado`, and a
//  `/votos` row's `tipoVoto` tie-break value is "Artigo 17".
//

import XCTest
@testable import Politica

final class BrazilCongressServiceTests: XCTestCase {

    // MARK: - Members (`GET /deputados`)

    private let deputadosFixture = Data("""
    {
      "dados": [
        {
          "id": 204554,
          "nome": "Fábia Rosa",
          "siglaPartido": "PT",
          "siglaUf": "SP",
          "idLegislatura": 57,
          "urlFoto": "https://www.camara.leg.br/internet/deputado/bandep/204554.jpg",
          "email": "dep.fabiarosa@camara.leg.br"
        },
        {
          "id": 121948,
          "nome": "João Exemplo",
          "siglaPartido": "  ",
          "siglaUf": "rj",
          "idLegislatura": 57,
          "urlFoto": null,
          "email": ""
        },
        { "id": null, "nome": "Sem Id" },
        { "id": 999, "nome": "   " }
      ],
      "links": [
        { "rel": "self", "href": "https://dadosabertos.camara.leg.br/api/v2/deputados?pagina=1" },
        { "rel": "next", "href": "https://dadosabertos.camara.leg.br/api/v2/deputados?pagina=2" }
      ]
    }
    """.utf8)

    func testDecodesDeputadosPage() {
        let members = BrazilCongressService.decodeMembers(deputadosFixture, legislatura: 57)
        // The null-id row and the blank-name row are dropped.
        XCTAssertEqual(members.count, 2)

        guard let fabia = members.first(where: { $0.camaraID == "204554" }) else {
            return XCTFail("expected Fábia Rosa in the roster")
        }
        XCTAssertEqual(fabia.name, "Fábia Rosa")
        XCTAssertEqual(fabia.party, "PT")
        XCTAssertEqual(fabia.uf, "SP")
        XCTAssertEqual(fabia.ufName, "São Paulo")
        XCTAssertEqual(fabia.legislatura, 57)
        XCTAssertEqual(fabia.email, "dep.fabiarosa@camara.leg.br")
        XCTAssertEqual(fabia.photoURL?.absoluteString,
                       "https://www.camara.leg.br/internet/deputado/bandep/204554.jpg")
        XCTAssertEqual(fabia.roleDescription, "Deputada/o Federal · São Paulo (PT)")
        XCTAssertEqual(fabia.publicProfileURL?.absoluteString,
                       "https://www.camara.leg.br/deputados/204554")
    }

    func testDecodeMembersFillsBlanksAndUppercasesUF() {
        let members = BrazilCongressService.decodeMembers(deputadosFixture, legislatura: 57)
        guard let joao = members.first(where: { $0.camaraID == "121948" }) else {
            return XCTFail("expected João Exemplo in the roster")
        }
        // Blank party sigla → placeholder rather than a dropped row.
        XCTAssertEqual(joao.party, "Sem partido")
        // Lower-case `siglaUf` is normalised.
        XCTAssertEqual(joao.uf, "RJ")
        // Empty photo / e-mail become nil.
        XCTAssertNil(joao.photoURL)
        XCTAssertNil(joao.email)
    }

    func testDecodeMembersReturnsEmptyOnGarbage() {
        XCTAssertTrue(BrazilCongressService.decodeMembers(Data("not json".utf8), legislatura: 57).isEmpty)
    }

    // MARK: - Bills (`GET /proposicoes`)

    private let proposicoesFixture = Data("""
    {
      "dados": [
        {
          "id": 2390001,
          "siglaTipo": "PL",
          "numero": 1234,
          "ano": 2025,
          "ementa": "Institui a Política Nacional de   Educação Digital\\n e dá outras providências."
        },
        {
          "id": 2390002,
          "siglaTipo": "PEC",
          "numero": 7,
          "ano": 2025,
          "ementa": ""
        },
        { "id": null, "siglaTipo": "PL" }
      ],
      "links": [ { "rel": "self", "href": "x" } ]
    }
    """.utf8)

    func testDecodesProposicoesPage() {
        let bills = BrazilCongressService.decodeBills(proposicoesFixture)
        // The null-id row is dropped; the blank-ementa row survives via fallback.
        XCTAssertEqual(bills.count, 2)

        guard let pl = bills.first(where: { $0.camaraID == "2390001" }) else {
            return XCTFail("expected PL 1234/2025")
        }
        XCTAssertEqual(pl.designation, "PL 1234/2025")
        // Whitespace/newlines in the ementa are collapsed.
        XCTAssertEqual(pl.summary,
                       "Institui a Política Nacional de Educação Digital e dá outras providências.")
        XCTAssertFalse(pl.isEnacted)
        XCTAssertEqual(pl.statusDescription, "PL 1234/2025")
        XCTAssertEqual(pl.publicURL?.absoluteString,
                       "https://www.camara.leg.br/proposicoesWeb/fichadetramitacao?idProposicao=2390001")

        guard let pec = bills.first(where: { $0.camaraID == "2390002" }) else {
            return XCTFail("expected PEC 7/2025")
        }
        // Blank ementa → the designation stands in as the summary.
        XCTAssertEqual(pec.summary, "PEC 7 /2025")
    }

    func testDecodesBillDetailWithStatusAndEnactment() {
        let json = Data("""
        {
          "dados": {
            "id": 2390001,
            "siglaTipo": "PL",
            "numero": 1234,
            "ano": 2025,
            "ementa": "Institui a Política Nacional de Educação Digital.",
            "ementaDetalhada": "Texto mais longo da ementa detalhada.",
            "dataApresentacao": "2025-02-11T14:30",
            "statusProposicao": {
              "dataHora": "2025-06-02T10:00:00",
              "descricaoTramitacao": "Transformado em Norma Jurídica",
              "descricaoSituacao": "Transformado em Norma Jurídica"
            }
          },
          "links": []
        }
        """.utf8)
        let bill = BrazilCongressService.decodeBillDetail(json)
        XCTAssertEqual(bill?.camaraID, "2390001")
        XCTAssertEqual(bill?.detailedSummary, "Texto mais longo da ementa detalhada.")
        XCTAssertEqual(bill?.situation, "Transformado em Norma Jurídica")
        XCTAssertTrue(bill?.isEnacted ?? false)
        XCTAssertNotNil(bill?.presentedOn)
        XCTAssertNotNil(bill?.lastUpdated)
        XCTAssertEqual(bill?.statusDescription, "PL 1234/2025 · Transformado em Norma Jurídica")
    }

    func testDecodeBillDetailReturnsNilOnGarbageOrNoId() {
        XCTAssertNil(BrazilCongressService.decodeBillDetail(Data("not json".utf8)))
        XCTAssertNil(BrazilCongressService.decodeBillDetail(Data(#"{"dados":{"siglaTipo":"PL"}}"#.utf8)))
    }

    // MARK: - Votes (`GET /votacoes` + `/votacoes/{id}/votos`)

    func testDecodesVotacoesListAsMetadataOnly() {
        let json = Data("""
        {
          "dados": [
            {
              "id": "2265603-43",
              "data": "2025-04-15",
              "dataHoraRegistro": "2025-04-15T20:52:07",
              "siglaOrgao": "PLEN",
              "descricao": "Aprovação do Projeto de Lei 1234/2025",
              "aprovacao": 1
            },
            { "id": "   " }
          ],
          "links": []
        }
        """.utf8)
        let votes = BrazilCongressService.decodeVotes(json)
        XCTAssertEqual(votes.count, 1)
        let vote = votes[0]
        XCTAssertEqual(vote.voteID, "2265603-43")
        XCTAssertEqual(vote.organ, "PLEN")
        XCTAssertEqual(vote.subject, "Aprovação do Projeto de Lei 1234/2025")
        // The API carries no result string; `passed` comes from `aprovacao`.
        XCTAssertNil(vote.outcome)
        XCTAssertTrue(vote.passed)
        XCTAssertNotNil(vote.date)
        // List rows carry no per-member breakdown.
        XCTAssertTrue(vote.memberVotes.isEmpty)
        XCTAssertEqual(vote.yesCount, 0)
    }

    func testDecodesVoteMembersAndPositions() {
        let json = Data("""
        {
          "dados": [
            { "tipoVoto": "Sim", "deputado_": { "id": 1, "nome": "A", "siglaPartido": "PT", "siglaUf": "sp" } },
            { "tipoVoto": "Não", "deputado_": { "id": 2, "nome": "B", "siglaPartido": "PL", "siglaUf": "RJ" } },
            { "tipoVoto": "Abstenção", "deputado_": { "id": 3, "nome": "C" } },
            { "tipoVoto": "Obstrução", "deputado_": { "id": 4, "nome": "D" } },
            { "tipoVoto": "nao", "deputado_": { "id": 5, "nome": "E" } },
            { "tipoVoto": "Artigo 17", "deputado_": { "id": 7, "nome": "G" } },
            { "tipoVoto": "???", "deputado_": { "id": 6, "nome": "F" } }
          ],
          "links": []
        }
        """.utf8)
        let members = BrazilCongressService.decodeVoteMembers(json)
        // The unrecognised "???" row is dropped.
        XCTAssertEqual(members.count, 6)
        XCTAssertEqual(members.first?.position, .yes)
        XCTAssertEqual(members.first?.uf, "SP")
        XCTAssertEqual(members.first(where: { $0.name == "E" })?.position, .no)
        XCTAssertEqual(members.first(where: { $0.name == "C" })?.id, "3")
        // "Artigo 17" — the live spelling of the President's tie-break vote.
        XCTAssertEqual(members.first(where: { $0.name == "G" })?.position, .presiding)
    }

    func testBrazilVotePositionAPIValueMapping() {
        XCTAssertEqual(BrazilVotePosition(apiValue: " SIM "), .yes)
        XCTAssertEqual(BrazilVotePosition(apiValue: "Não"), .no)
        XCTAssertEqual(BrazilVotePosition(apiValue: "nao"), .no)
        XCTAssertEqual(BrazilVotePosition(apiValue: "abstencao"), .abstain)
        XCTAssertEqual(BrazilVotePosition(apiValue: "Artigo 17"), .presiding)
        XCTAssertEqual(BrazilVotePosition(apiValue: "art. 17"), .presiding)
        XCTAssertNil(BrazilVotePosition(apiValue: nil))
        XCTAssertNil(BrazilVotePosition(apiValue: "talvez"))
    }

    func testBrazilVotePassedFallsBackToApprovalFlagThenTally() {
        let byFlag = BrazilVote(voteID: "v1", subject: "s", approvalFlag: 0, yesCount: 300, noCount: 10)
        XCTAssertFalse(byFlag.passed)
        let byTally = BrazilVote(voteID: "v2", subject: "s", yesCount: 250, noCount: 240)
        XCTAssertTrue(byTally.passed)
        XCTAssertEqual(byTally.tallyDescription, "Sim 250 · Não 240 · Abstenção 0")
    }

    // MARK: - CamaraDate

    func testCamaraDateParsesBareDayMinuteAndSecond() {
        XCTAssertNotNil(CamaraDate.parse("2025-04-15"))
        XCTAssertNotNil(CamaraDate.parse("2025-04-15T20:52"))
        XCTAssertNotNil(CamaraDate.parse("2025-04-15T20:52:07"))
    }

    func testCamaraDateReturnsNilForEmptyAndGarbage() {
        XCTAssertNil(CamaraDate.parse(nil))
        XCTAssertNil(CamaraDate.parse(""))
        XCTAssertNil(CamaraDate.parse("15/04/2025"))
        XCTAssertNil(CamaraDate.parse("not a date"))
    }

    // MARK: - Errors

    func testServiceErrorsAreUserFacing() {
        XCTAssertFalse((BrazilCongressService.ServiceError.badURL.errorDescription ?? "").isEmpty)
        XCTAssertFalse((BrazilCongressService.ServiceError.badResponse(500).errorDescription ?? "").isEmpty)
        XCTAssertFalse((BrazilCongressService.ServiceError.decodeFailed.errorDescription ?? "").isEmpty)
    }
}
