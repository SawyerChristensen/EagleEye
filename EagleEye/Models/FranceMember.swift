//
//  FranceMember.swift
//  EagleEye
//
//  A sitting deputy (député) of the Assemblée nationale, France's lower house,
//  tracked separately from `Representative` — and from `UKMember` /
//  `CanadaMember` / `IrelandMember` / `GermanyMember` / `BrazilMember` /
//  `NetherlandsMember` / `SwedenMember` / `NorwayMember` — since the Assemblée's
//  roster comes from the keyless `nosdeputes.fr` REST wrapper (Regards Citoyens)
//  over the Assemblée nationale open data, keyed by a numeric `id` and a `slug`,
//  carrying a `groupe_sigle` parliamentary group, a `nom_circo` /
//  `num_circo` / `num_deptmt` constituency, and a `sexe` ("H" / "F") — none of
//  the Congress.gov fields `Representative` is built around.
//
//  MODEL-FIT NOTE. Unlike Sweden / Norway / the Netherlands / Brazil, France
//  elects its 577 Assemblée nationale députés from single-member constituencies
//  (circonscriptions législatives) by two-round majority vote — so (like the UK /
//  Canada / Ireland / Australia / Germany) a member's `constituency` here is a
//  drawable single-member seat, and a later map subtask draws circonscriptions
//  as real districts a world-zoom tap can resolve to the sitting député. The
//  Sénat is bicameral France's upper house — a deferred chamber like the Seanad /
//  Bundesrat / Senado / Eerste Kamer.
//
//  Scaffolding for the "implement Politica for France" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask. France is a French-language market: an `fr` i18n pass on the
//  app's own UI chrome is tracked as its own subtask (the member/bill *content*
//  already comes back in French from the API).
//

import Foundation

/// A sitting deputy (député) of the Assemblée nationale.
struct FranceMember: Identifiable, Codable, Hashable {
    let id: UUID
    /// The member's display name (`nom`), e.g. "Yaël Braun-Pivet".
    let name: String
    /// The short parliamentary-group code the member sits with (`groupe_sigle`),
    /// e.g. "RE", "RN", "LFI-NFP", "LR", "SOC", "DEM", "HOR", "EcoS", "GDR",
    /// "LIOT". A raw string rather than an enum, matching the other national
    /// member models.
    let party: String
    /// The group's full French name (`groupe.nom`), when known, e.g.
    /// "Renaissance".
    let partyName: String?
    /// The financially-attached party (`parti_ratt_financier`), when reported —
    /// distinct from the parliamentary group.
    let financialParty: String?
    /// The constituency label the member was elected in (`nom_circo` plus the
    /// circonscription number), e.g. "Yvelines (5e circonscription)".
    let constituency: String?
    /// The département number the constituency sits in (`num_deptmt`), e.g. "78",
    /// "2A", "971".
    let departmentCode: String?
    /// The circonscription number within the département (`num_circo`), e.g. 5.
    let circonscriptionNumber: Int?
    /// `nosdeputes.fr`'s stable numeric identifier for this person (`id`),
    /// stringified.
    let personID: String
    /// The URL slug `nosdeputes.fr` addresses the member by (`slug`), e.g.
    /// "yael-braun-pivet" — used for the per-member detail fetch and the
    /// portrait.
    let slug: String
    /// The member's birth year, parsed from `date_naissance` when reported.
    let birthYear: Int?
    /// `"H"` / `"F"` as the API reports it (`sexe`), when known.
    let gender: String?
    /// The member's stated profession (`profession`), when reported.
    let profession: String?

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        partyName: String? = nil,
        financialParty: String? = nil,
        constituency: String? = nil,
        departmentCode: String? = nil,
        circonscriptionNumber: Int? = nil,
        personID: String,
        slug: String,
        birthYear: Int? = nil,
        gender: String? = nil,
        profession: String? = nil
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.partyName = partyName
        self.financialParty = financialParty
        self.constituency = constituency
        self.departmentCode = departmentCode
        self.circonscriptionNumber = circonscriptionNumber
        self.personID = personID
        self.slug = slug
        self.birthYear = birthYear
        self.gender = gender
        self.profession = profession
    }

    /// e.g. "Députée · RE" / "Député · RN" — feminised when `gender` is "F".
    var roleDescription: String {
        let title = (gender?.uppercased() == "F") ? "Députée" : "Député"
        return "\(title) · \(party)"
    }

    /// The member's official portrait, served by `nosdeputes.fr` and addressed by
    /// the same `slug` the API uses (the caller decides whether to request it).
    var portraitURL: URL? {
        URL(string: "https://www.nosdeputes.fr/depute/photo/\(slug)/240")
    }

    /// The member's page on `nosdeputes.fr` — good enough for a "read more"
    /// affordance.
    var publicProfileURL: URL? {
        URL(string: "https://www.nosdeputes.fr/\(slug)")
    }
}
