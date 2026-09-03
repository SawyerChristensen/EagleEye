//
//  GermanyMember.swift
//  EagleEye
//
//  A member of the Bundestag (the German federal parliament), tracked separately
//  from `Representative` — and from `UKMember` / `CanadaMember` / `IrelandMember`
//  — since the Bundestag publishes its roster through the official DIP API
//  (`search.dip.bundestag.de/api/v1`), keyed by a stable string "id", carrying a
//  Fraktion (parliamentary group) name, a Bundesland, and — for the ~half of
//  members who hold a direct mandate — a numbered Wahlkreis rather than any of
//  the Congress.gov fields `Representative` is built around.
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
    /// "Nordrhein-Westfalen". `nil` when DIP doesn't report one for the row.
    let bundesland: String?
    /// The number of the member's Wahlkreis (single-member constituency), for
    /// members who hold a direct mandate. `nil` for members who entered via a
    /// party's Landesliste. DIP publishes the number, not a name.
    let wahlkreisNummer: Int?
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
        wahlkreisNummer: Int? = nil,
        wahlperiode: Int,
        dipID: String
    ) {
        self.id = id
        self.name = name
        self.fraktion = fraktion
        self.bundesland = bundesland
        self.wahlkreisNummer = wahlkreisNummer
        self.wahlperiode = wahlperiode
        self.dipID = dipID
    }

    /// Whether the member holds a directly-elected constituency seat (as opposed
    /// to a Landesliste seat).
    var hasDirectMandate: Bool { wahlkreisNummer != nil }

    /// e.g. "MdB · Wahlkreis 213 · Bayern (CDU/CSU)" or "MdB · Berlin (SPD)".
    var roleDescription: String {
        var parts = ["MdB"]
        if let wahlkreisNummer { parts.append("Wahlkreis \(wahlkreisNummer)") }
        if let bundesland, !bundesland.isEmpty { parts.append(bundesland) }
        return "\(parts.joined(separator: " · ")) (\(fraktion))"
    }
}
