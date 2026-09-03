//
//  NetherlandsMember.swift
//  EagleEye
//
//  A member of the Tweede Kamer der Staten-Generaal (the directly-elected lower
//  house of the Dutch parliament), tracked separately from `Representative` — and
//  from `UKMember` / `CanadaMember` / `IrelandMember` / `GermanyMember` /
//  `BrazilMember` — since the Tweede Kamer publishes its roster through the
//  official keyless OData API at `gegevensmagazijn.tweedekamer.nl/OData/v4/2.0`,
//  keyed by a GUID `Id` and carrying a `Fractie` (parliamentary party) via the
//  `FractieZetelPersoon` → `FractieZetel` → `Fractie` link rather than any of the
//  Congress.gov fields `Representative` is built around.
//
//  MODEL-FIT NOTE. The Netherlands elects all 150 Tweede Kamer seats in a single
//  nationwide constituency by open-list proportional representation — there are
//  no geographic districts. So there is no per-member seat here; the member's
//  "seat" is simply their party. A later map subtask draws the 12 provincies as a
//  context layer (like Brazil's federal units), not district polygons, and there
//  is no single-member seat to resolve on a map tap. The 75-seat Eerste Kamer
//  (Senate, indirectly elected by the provincial legislatures) is out of scope
//  for this first slice — mirroring how `IrelandMember` keeps the Seanad,
//  `GermanyMember` the Bundesrat, and `BrazilMember` the Senado at arm's length;
//  a later subtask can add it.
//
//  Scaffolding for the "implement Politica for the Netherlands" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task. The Netherlands is a
//  Dutch-language market: an `nl` i18n pass on the app's own UI chrome is tracked
//  as its own subtask before the Netherlands screens ship (the member/bill
//  *content* already comes back in Dutch from the OData API).
//

import Foundation

/// A sitting member (lid) of the Tweede Kamer.
struct NetherlandsMember: Identifiable, Codable, Hashable {
    let id: UUID
    /// The member's display name, assembled from the OData `Persoon` name parts
    /// (`Roepnaam`/`Voornamen` + `Tussenvoegsel` + `Achternaam`), e.g.
    /// "Ismail el Abassi", "Inge van Dijk".
    let name: String
    /// The abbreviation of the parliamentary party (`Fractie.Afkorting`) the
    /// member currently sits with, e.g. "VVD", "D66", "PVV", "GroenLinks-PvdA".
    /// A raw string rather than an enum, matching how `UKMember` / `CanadaMember`
    /// / `IrelandMember` / `GermanyMember` / `BrazilMember` keep their party
    /// lists (the Dutch party system is large and shifts between elections).
    let party: String
    /// The party's full Dutch name (`Fractie.NaamNL`), when known, e.g.
    /// "Volkspartij voor Vrijheid en Democratie".
    let partyName: String?
    /// The Tweede Kamer's stable GUID for this person (`Persoon.Id`), usable to
    /// fetch further per-member detail or the portrait image later.
    let personID: String
    /// The Tweede Kamer's short integer person number (`Persoon.Nummer`), when
    /// present — a more human-readable handle than the GUID.
    let personNumber: Int?
    /// The member's place of residence (`Persoon.Woonplaats`), when disclosed.
    let residence: String?
    /// `"man"` / `"vrouw"` as the API reports it (`Persoon.Geslacht`), when known.
    let gender: String?

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        partyName: String? = nil,
        personID: String,
        personNumber: Int? = nil,
        residence: String? = nil,
        gender: String? = nil
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.partyName = partyName
        self.personID = personID
        self.personNumber = personNumber
        self.residence = residence
        self.gender = gender
    }

    /// e.g. "Tweede Kamerlid · VVD".
    var roleDescription: String {
        "Tweede Kamerlid · \(party)"
    }

    /// The member's official portrait, served straight from the OData API's
    /// per-person `resource` endpoint (a JPEG when `Persoon.ContentType` is an
    /// image type — the caller decides whether to request it).
    var portraitURL: URL? {
        URL(string: "https://gegevensmagazijn.tweedekamer.nl/OData/v4/2.0/Persoon/\(personID)/resource")
    }

    /// The member's page on the Tweede Kamer website. There is no per-member
    /// slug in the API, so this is a name search on tweedekamer.nl — good enough
    /// for a "read more" affordance.
    var publicProfileURL: URL? {
        var components = URLComponents(string: "https://www.tweedekamer.nl/kamerleden_en_commissies/alle_kamerleden")
        components?.queryItems = [URLQueryItem(name: "zoekterm", value: name)]
        return components?.url
    }
}
