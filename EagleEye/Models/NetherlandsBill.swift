//
//  NetherlandsBill.swift
//  EagleEye
//
//  A legislative proposal (wetsvoorstel) before the Tweede Kamer, as reported by
//  the OData API's `Zaak` entity filtered to `Soort eq 'Wetgeving'`. Kept as its
//  own model rather than folded into `Bill` / `UKBill` / `CanadaBill` /
//  `IrelandBill` / `GermanyBill` / `BrazilBill`: the Tweede Kamer identifies a
//  matter by a GUID plus a `2025Z12345`-style `Nummer`, groups it under a
//  numbered `Kamerstukdossier`, uses its own Dutch status vocabulary
//  (`Status` / `HuidigeBehandelstatus`), and carries none of the Congress.gov
//  identifiers `Bill` is built around — the same reasoning that kept `StateBill`
//  and the other national bill models separate.
//
//  Scaffolding for the "implement Politica for the Netherlands" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A legislative proposal moving through (or already concluded by) the Tweede
/// Kamer. The app's bill primitive maps onto a `Zaak` of `Soort` "Wetgeving"
/// (government or initiative legislation).
struct NetherlandsBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Tweede Kamer's GUID for the matter (`Zaak.Id`). A matter is fetched by
    /// this alone.
    let zaakID: String
    /// The case number, e.g. "2026Z17741" (`Zaak.Nummer`).
    let number: String
    /// The full official title of the proposal (`Zaak.Titel`), used as the
    /// summary/heading line.
    let title: String
    /// A short citing title (`Zaak.Citeertitel`), e.g. "Wet inroepbevoegdheid
    /// ACM", when the proposal has one.
    let citationTitle: String?
    /// The matter's publication status (`Zaak.Status`), e.g. "Vrijgegeven".
    let status: String?
    /// The current handling status in the Kamer's own wording
    /// (`Zaak.HuidigeBehandelstatus`), when known.
    let handlingStatus: String?
    /// The parliamentary year the matter belongs to (`Zaak.Vergaderjaar`), e.g.
    /// "2025-2026".
    let parliamentaryYear: String?
    /// The number of the `Kamerstukdossier` the matter is filed under, when the
    /// detail expand supplies one, e.g. 36774.
    let dossierNumber: Int?
    /// The date the matter was started (`Zaak.GestartOp`).
    let startedOn: Date?
    /// Whether the matter has been closed out (`Zaak.Afgedaan`).
    let concluded: Bool
    /// The names of the proposal's submitters (`ZaakActor` rows with
    /// `Relatie == "Indiener"`), e.g. ["minister van Buitenlandse Zaken"].
    let submitters: [String]

    init(
        id: UUID = UUID(),
        zaakID: String,
        number: String,
        title: String,
        citationTitle: String? = nil,
        status: String? = nil,
        handlingStatus: String? = nil,
        parliamentaryYear: String? = nil,
        dossierNumber: Int? = nil,
        startedOn: Date? = nil,
        concluded: Bool = false,
        submitters: [String] = []
    ) {
        self.id = id
        self.zaakID = zaakID
        self.number = number
        self.title = title
        self.citationTitle = citationTitle
        self.status = status
        self.handlingStatus = handlingStatus
        self.parliamentaryYear = parliamentaryYear
        self.dossierNumber = dossierNumber
        self.startedOn = startedOn
        self.concluded = concluded
        self.submitters = submitters
    }

    /// A short human label for the proposal, e.g. "Kamerstuk 36774" when a
    /// dossier number is known, otherwise the raw case number.
    var designation: String {
        if let dossierNumber { return "Kamerstuk \(dossierNumber)" }
        return number
    }

    /// A short status line for a feed row, e.g. "2026Z17741 · In behandeling".
    var statusDescription: String {
        let detail = handlingStatus ?? status
        guard let detail, !detail.isEmpty else { return designation }
        return "\(designation) · \(detail)"
    }

    /// The proposal's page on the Tweede Kamer website, keyed by case number.
    var publicURL: URL? {
        var components = URLComponents(string: "https://www.tweedekamer.nl/kamerstukken/wetsvoorstellen")
        components?.queryItems = [URLQueryItem(name: "zoekterm", value: number)]
        return components?.url
    }
}
