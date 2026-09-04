//
//  SwedenMember.swift
//  EagleEye
//
//  A member (ledamot) of the Riksdag, Sweden's unicameral national parliament,
//  tracked separately from `Representative` — and from `UKMember` /
//  `CanadaMember` / `IrelandMember` / `GermanyMember` / `BrazilMember` /
//  `NetherlandsMember` — since the Riksdag publishes its roster through the
//  official keyless open-data API at `data.riksdagen.se` (`/personlista/`), keyed
//  by an `intressent_id` string and carrying a one-letter `parti` code plus a
//  `valkrets` (electoral constituency) rather than any of the Congress.gov fields
//  `Representative` is built around.
//
//  MODEL-FIT NOTE. Sweden fills all 349 Riksdag seats by party-list proportional
//  representation across 29 multi-member constituencies (valkretsar) grouped on
//  the 21 counties (län) — there are no single-member districts. So a member's
//  `constituency` here is a multi-member area, not a drawable one-member seat: a
//  later map subtask draws the counties/valkretsar as a context layer (like
//  Brazil's federal units / the Dutch provincies), not district polygons, and
//  there is no single-member seat to resolve on a map tap. Sweden has been
//  unicameral since the Andra kammaren was abolished in 1971, so — unlike
//  `IrelandMember` (Seanad), `GermanyMember` (Bundesrat), `BrazilMember`
//  (Senado), and `NetherlandsMember` (Eerste Kamer) — there is no deferred upper
//  chamber.
//
//  Scaffolding for the "implement Politica for Sweden" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task. Sweden is a
//  Swedish-language market: an `sv` i18n pass on the app's own UI chrome is
//  tracked as its own subtask before the Sweden screens ship (the member/bill
//  *content* already comes back in Swedish from the API).
//

import Foundation

/// A sitting member (ledamot) of the Riksdag.
struct SwedenMember: Identifiable, Codable, Hashable {
    let id: UUID
    /// The member's display name, assembled from the API's `tilltalsnamn`
    /// (given/preferred name) + `efternamn` (surname), e.g. "Anna Andersson".
    let name: String
    /// The one- or two-letter party code (`parti`) the member sits with, e.g.
    /// "S", "M", "SD", "C", "V", "KD", "MP", "L". A raw string rather than an
    /// enum, matching how the other national member models keep their party
    /// lists.
    let party: String
    /// The multi-member electoral constituency the member was elected in
    /// (`valkrets`), e.g. "Stockholms kommun", "Västra Götalands läns västra".
    let constituency: String?
    /// The Riksdag's stable identifier for this person (`intressent_id`), usable
    /// to fetch further per-member detail later.
    let personID: String
    /// The member's birth year (`fodd_ar`), when reported.
    let birthYear: Int?
    /// `"man"` / `"kvinna"` as the API reports it (`kon`), when known.
    let gender: String?
    /// The API's status line for the member (`status`), e.g. "Tjänstgörande
    /// riksdagsledamot", "Tjänstgörande ersättare".
    let status: String?
    /// The absolute URL of the member's official portrait (`bild_url_192`), when
    /// present.
    let portraitURLString: String?

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        constituency: String? = nil,
        personID: String,
        birthYear: Int? = nil,
        gender: String? = nil,
        status: String? = nil,
        portraitURLString: String? = nil
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.constituency = constituency
        self.personID = personID
        self.birthYear = birthYear
        self.gender = gender
        self.status = status
        self.portraitURLString = portraitURLString
    }

    /// e.g. "Riksdagsledamot · S".
    var roleDescription: String {
        "Riksdagsledamot · \(party)"
    }

    /// The member's official portrait URL, when the API supplied one.
    var portraitURL: URL? {
        portraitURLString.flatMap { URL(string: $0) }
    }

    /// The member's page on riksdagen.se. There is no per-member slug in the
    /// open-data API, so this is a name search on the public site — good enough
    /// for a "read more" affordance (mirrors `NetherlandsMember.publicProfileURL`).
    var publicProfileURL: URL? {
        var components = URLComponents(string: "https://www.riksdagen.se/sv/sok/")
        components?.queryItems = [
            URLQueryItem(name: "q", value: name),
            URLQueryItem(name: "avd", value: "ledamoter"),
        ]
        return components?.url
    }
}
