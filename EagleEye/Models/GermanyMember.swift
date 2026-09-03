//
//  GermanyMember.swift
//  EagleEye
//
//  A member of the Bundestag (the German federal parliament), tracked separately
//  from `Representative` — and from `UKMember` / `CanadaMember` / `IrelandMember`
//  — since the Bundestag publishes its roster through the official DIP API
//  (`search.dip.bundestag.de/api/v1`), keyed by a stable string "id" and carrying
//  a Fraktion (parliamentary group) name rather than any of the Congress.gov
//  fields `Representative` is built around.
//
//  NOTE (verified live against DIP `/person`, 2026-09-03): the `/person`
//  endpoint does NOT publish a Wahlkreis number or an MdB's Bundesland. It only
//  carries a sparse `wahlkreiszusatz` place-name (DIP fills it in for a handful
//  of members to disambiguate identical names), surfaced here as `wahlkreis`.
//  `bundesland` is therefore always `nil` for now; both are kept on the model so
//  a later map/boundary subtask can enrich them from the Bundeswahlleiterin
//  Wahlkreis dataset.
//
//  Scaffolding for the "implement Politica for Germany" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task. This is the first
//  non-English country: a German-language i18n pass on the app's own UI chrome
//  is tracked as its own subtask before the Germany screens ship.
//

import Foundation

/// A sitting member of the Bundestag.
///
/// Germany has one directly-relevant chamber for a "your representatives" app:
/// the Bundestag is directly elected and drives everything the app needs. The
/// Bundesrat is a council of state-government delegates rather than elected
/// legislators, so it is out of scope here (mirroring how `IrelandMember` keeps
/// the Seanad at arm's length).
struct GermanyMember: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    /// The parliamentary group (Fraktion) the member sits with, as DIP reports
    /// it — e.g. "SPD", "CDU/CSU", "BÜNDNIS 90/DIE GRÜNEN", "AfD", "Die Linke",
    /// "Fraktionslos". A raw string rather than an enum, matching how
    /// `UKMember` / `CanadaMember` / `IrelandMember` keep their party lists.
    let fraktion: String
    /// The federal state (Bundesland) the member was elected in, e.g. "Bayern",
    /// "Nordrhein-Westfalen". Always `nil` at present — DIP's `/person` endpoint
    /// only reports a Bundesland for Bundesrat delegates, not for MdBs.
    let bundesland: String?
    /// The member's Wahlkreis (single-member constituency) as free text, e.g.
    /// "Duisburg", "Altötting". DIP's `/person` endpoint publishes this
    /// (`wahlkreiszusatz`) only sparsely — for members it needs to disambiguate
    /// from a namesake — so it is `nil` for most rows, not just Landesliste
    /// members. DIP exposes no Wahlkreis number.
    let wahlkreis: String?
    /// The electoral term this roster row is for, e.g. 21 for the Bundestag
    /// elected in February 2025.
    let wahlperiode: Int
    /// DIP's stable identifier for this person, usable to fetch further
    /// per-member detail later.
    let dipID: String

    init(
        id: UUID = UUID(),
        name: String,
        fraktion: String,
        bundesland: String? = nil,
        wahlkreis: String? = nil,
        wahlperiode: Int,
        dipID: String
    ) {
        self.id = id
        self.name = name
        self.fraktion = fraktion
        self.bundesland = bundesland
        self.wahlkreis = wahlkreis
        self.wahlperiode = wahlperiode
        self.dipID = dipID
    }

    /// Whether DIP records a Wahlkreis for this member. Note this is *not* a
    /// reliable "holds a direct mandate" signal — DIP populates `wahlkreis`
    /// sparsely (see the property doc) — only that a constituency name is known.
    var hasKnownWahlkreis: Bool { wahlkreis != nil }

    /// e.g. "MdB · Wahlkreis Altötting · Bayern (CDU/CSU)" or "MdB (SPD)".
    var roleDescription: String {
        var parts = ["MdB"]
        if let wahlkreis, !wahlkreis.isEmpty { parts.append("Wahlkreis \(wahlkreis)") }
        if let bundesland, !bundesland.isEmpty { parts.append(bundesland) }
        return "\(parts.joined(separator: " · ")) (\(fraktion))"
    }

    /// No stable public per-member URL is derivable from `dipID`: the DIP web
    /// portal (`dip.bundestag.de`) only deep-links to documents and votes, and
    /// bundestag.de's biography pages are keyed by a name slug DIP does not
    /// publish. Left `nil` until a per-ID source turns up.
    var publicProfileURL: URL? { nil }
}
