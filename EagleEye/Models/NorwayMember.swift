//
//  NorwayMember.swift
//  EagleEye
//
//  A sitting representative (stortingsrepresentant) of the Storting, Norway's
//  unicameral national parliament, tracked separately from `Representative` — and
//  from `UKMember` / `CanadaMember` / `IrelandMember` / `GermanyMember` /
//  `BrazilMember` / `NetherlandsMember` / `SwedenMember` — since the Storting
//  publishes its roster through the official keyless open-data API at
//  `data.stortinget.no` (`/eksport/dagensrepresentanter`), keyed by a short
//  string `id`, carrying a nested `parti` (`{id, navn}`) and a `fylke`
//  (electoral district / county) rather than any of the Congress.gov fields
//  `Representative` is built around.
//
//  MODEL-FIT NOTE. Norway fills all 169 Storting seats by party-list
//  proportional representation across 19 multi-member electoral districts
//  (valgdistrikter) that coincide with the pre-2020 counties (fylker) — there are
//  no single-member districts. So a member's `constituency` here is a
//  multi-member area, not a drawable one-member seat: a later map subtask draws
//  the counties/valgdistrikter as a context layer (like Brazil's federal units /
//  the Dutch provincies / the Swedish län), not district polygons, and there is
//  no single-member seat to resolve on a map tap. The Storting has been formally
//  unicameral since 2009 (the Odelsting/Lagting division was abolished), so —
//  unlike `IrelandMember` (Seanad), `GermanyMember` (Bundesrat), `BrazilMember`
//  (Senado), and `NetherlandsMember` (Eerste Kamer), and like `SwedenMember` —
//  there is no deferred upper chamber.
//
//  Scaffolding for the "implement Politica for Norway" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task. Norway is a
//  Norwegian-language market: an `nb` i18n pass on the app's own UI chrome is
//  tracked as its own subtask before the Norway screens ship (the member/bill
//  *content* already comes back in Norwegian from the API).
//

import Foundation

/// A sitting representative (representant) of the Storting.
struct NorwayMember: Identifiable, Codable, Hashable {
    let id: UUID
    /// The member's display name, assembled from the API's `fornavn` (given
    /// name) + `etternavn` (surname), e.g. "Jonas Gahr Støre".
    let name: String
    /// The short party code the member sits with (`parti.id`), e.g. "A", "H",
    /// "FrP", "SV", "Sp", "V", "KrF", "MDG", "R", "PF". A raw string rather than
    /// an enum, matching how the other national member models keep their party
    /// lists.
    let party: String
    /// The party's full Norwegian name (`parti.navn`), when known, e.g.
    /// "Arbeiderpartiet".
    let partyName: String?
    /// The multi-member electoral district the member was elected in
    /// (`fylke.navn`), e.g. "Oslo", "Hordaland", "Nord-Trøndelag".
    let constituency: String?
    /// The Storting's stable identifier for this person (`id`), usable to fetch
    /// further per-member detail or the portrait image later.
    let personID: String
    /// The member's birth year, parsed from `foedselsdato` when reported.
    let birthYear: Int?
    /// `"mann"` / `"kvinne"` as the API reports it (`kjoenn`), when known.
    let gender: String?
    /// Whether the person is currently seated as a substitute
    /// (`vara_representant`) standing in for an absent member.
    let isSubstitute: Bool

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        partyName: String? = nil,
        constituency: String? = nil,
        personID: String,
        birthYear: Int? = nil,
        gender: String? = nil,
        isSubstitute: Bool = false
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.partyName = partyName
        self.constituency = constituency
        self.personID = personID
        self.birthYear = birthYear
        self.gender = gender
        self.isSubstitute = isSubstitute
    }

    /// e.g. "Stortingsrepresentant · A" — "Vararepresentant · A" when the person
    /// is currently seated as a substitute.
    var roleDescription: String {
        "\(isSubstitute ? "Vararepresentant" : "Stortingsrepresentant") · \(party)"
    }

    /// The member's official portrait, served straight from the open-data API's
    /// `personbilde` endpoint (the caller decides whether to request it).
    var portraitURL: URL? {
        var components = URLComponents(string: "https://data.stortinget.no/eksport/personbilde")
        components?.queryItems = [
            URLQueryItem(name: "personid", value: personID),
            URLQueryItem(name: "storrelse", value: "stort"),
        ]
        return components?.url
    }

    /// The member's page on stortinget.no, addressed by the same `perid` the
    /// open-data API uses — good enough for a "read more" affordance.
    var publicProfileURL: URL? {
        var components = URLComponents(
            string: "https://www.stortinget.no/no/Representanter-og-komiteer/Representantene/Representant/"
        )
        components?.queryItems = [URLQueryItem(name: "perid", value: personID)]
        return components?.url
    }
}
