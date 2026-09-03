//
//  BrazilMember.swift
//  EagleEye
//
//  A member of the Câmara dos Deputados (the lower house of Brazil's Congresso
//  Nacional), tracked separately from `Representative` — and from `UKMember` /
//  `CanadaMember` / `IrelandMember` / `GermanyMember` — since the Câmara
//  publishes its roster through the official open-data API
//  (`dadosabertos.camara.leg.br/api/v2`), keyed by a stable integer "id" and
//  carrying a party sigla ("siglaPartido") + state sigla ("siglaUf") rather than
//  any of the Congress.gov fields `Representative` is built around.
//
//  MODEL-FIT NOTE. Brazil elects its 513 deputados by open-list proportional
//  representation within each of the 26 states + the Distrito Federal — there are
//  no single-member districts. So the geographic seat here is the *state*
//  (`uf`), not a constituency, and a later map subtask draws state boundaries
//  rather than district polygons. The 81-seat Senado Federal is directly elected
//  too, but it is out of scope for this first slice (mirroring how
//  `IrelandMember` keeps the Seanad and `GermanyMember` the Bundesrat at arm's
//  length); a later subtask can add it.
//
//  Scaffolding for the "implement Politica for Brazil" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task. Brazil is a
//  Portuguese-language market: a Brazilian-Portuguese i18n pass on the app's own
//  UI chrome is tracked as its own subtask before the Brazil screens ship (the
//  member/bill *content* already comes back in Portuguese from the Câmara API).
//

import Foundation

/// A sitting deputy (deputado federal) of the Câmara dos Deputados.
struct BrazilMember: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    /// The party the member sits with, as the Câmara API reports it in
    /// `siglaPartido` — e.g. "PT", "PL", "MDB", "PSDB", "PSOL". A raw string
    /// rather than an enum, matching how `UKMember` / `CanadaMember` /
    /// `IrelandMember` / `GermanyMember` keep their party lists (Brazil's party
    /// system is large and volatile).
    let party: String
    /// The two-letter sigla of the federal unit (state or the Distrito Federal)
    /// the member was elected in, e.g. "SP", "RJ", "BA", "DF". This is the
    /// member's geographic seat — deputados are elected statewide, not by
    /// district.
    let uf: String
    /// The number of the legislatura (four-year term) this roster row is for,
    /// e.g. 57 for the term that began in February 2023.
    let legislatura: Int?
    /// The Câmara's stable integer identifier for this deputy, usable to fetch
    /// further per-member detail later. Stored as a string for parity with the
    /// other legislature member models.
    let camaraID: String
    /// The member's official portrait URL, when the API supplies one.
    let photoURL: URL?
    /// The member's official parliamentary e-mail, when the API supplies one.
    let email: String?

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        uf: String,
        legislatura: Int? = nil,
        camaraID: String,
        photoURL: URL? = nil,
        email: String? = nil
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.uf = uf
        self.legislatura = legislatura
        self.camaraID = camaraID
        self.photoURL = photoURL
        self.email = email
    }

    /// The full name of the member's federal unit, e.g. "São Paulo" for "SP".
    /// Falls back to the raw sigla for an unrecognised code.
    var ufName: String { Self.ufNames[uf.uppercased()] ?? uf }

    /// e.g. "Deputada/o Federal · São Paulo (PT)".
    var roleDescription: String {
        "Deputada/o Federal · \(ufName) (\(party))"
    }

    /// The member's public page on the Câmara portal.
    var publicProfileURL: URL? {
        URL(string: "https://www.camara.leg.br/deputados/\(camaraID)")
    }

    /// The 26 states + Distrito Federal, sigla → name. Used only for display.
    static let ufNames: [String: String] = [
        "AC": "Acre", "AL": "Alagoas", "AP": "Amapá", "AM": "Amazonas",
        "BA": "Bahia", "CE": "Ceará", "DF": "Distrito Federal", "ES": "Espírito Santo",
        "GO": "Goiás", "MA": "Maranhão", "MT": "Mato Grosso", "MS": "Mato Grosso do Sul",
        "MG": "Minas Gerais", "PA": "Pará", "PB": "Paraíba", "PR": "Paraná",
        "PE": "Pernambuco", "PI": "Piauí", "RJ": "Rio de Janeiro",
        "RN": "Rio Grande do Norte", "RS": "Rio Grande do Sul", "RO": "Rondônia",
        "RR": "Roraima", "SC": "Santa Catarina", "SP": "São Paulo",
        "SE": "Sergipe", "TO": "Tocantins",
    ]
}
