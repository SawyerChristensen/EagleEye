//
//  FranceBill.swift
//  EagleEye
//
//  A legislative dossier (dossier législatif) before the Assemblée nationale, as
//  reported by the `nosdeputes.fr` `/dossiers/json` list and
//  `/dossier/{slug}/json` detail endpoints. Kept as its own model rather than
//  folded into `Bill` / `UKBill` / `CanadaBill` / `IrelandBill` / `GermanyBill`
//  / `BrazilBill` / `NetherlandsBill` / `SwedenBill` / `NorwayBill`: a French
//  dossier is identified by a `slug`, tracks a "projet de loi" (government) vs
//  "proposition de loi" (member) distinction, and buckets by the current
//  législature (the 17th, since 2024) — none of the Congress.gov identifiers
//  `Bill` is built around.
//
//  Scaffolding for the "implement Politica for France" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A legislative dossier moving through the Assemblée nationale. The app's bill
/// primitive maps onto one `/dossiers/json` row.
struct FranceBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The `nosdeputes.fr` slug the dossier is addressed by (`id` / `slug`),
    /// e.g. "pjl-finances-2025". A dossier is fetched by this alone
    /// (`/dossier/{slug}/json`).
    let dossierID: String
    /// The dossier's title (`titre`), used as the summary/heading line.
    let title: String
    /// A shorter label (`titre_court` / `sous_titre`), when it differs from
    /// `title`.
    let shortTitle: String?
    /// A short explanatory blurb, when the API supplies one.
    let summary: String?
    /// The document type in the API's own wording, e.g. "projet de loi",
    /// "proposition de loi", "proposition de résolution".
    let documentType: String?
    /// The législature the dossier belongs to (`legislature`), e.g. "17".
    let legislature: String?
    /// The dossier's stage/status text, when reported.
    let status: String?
    /// When the dossier was last active, when reported.
    let lastUpdated: Date?
    /// The canonical Assemblée nationale URL for the dossier
    /// (`url_dossier_an`), when supplied.
    let officialURLString: String?

    init(
        id: UUID = UUID(),
        dossierID: String,
        title: String,
        shortTitle: String? = nil,
        summary: String? = nil,
        documentType: String? = nil,
        legislature: String? = nil,
        status: String? = nil,
        lastUpdated: Date? = nil,
        officialURLString: String? = nil
    ) {
        self.id = id
        self.dossierID = dossierID
        self.title = title
        self.shortTitle = shortTitle
        self.summary = summary
        self.documentType = documentType
        self.legislature = legislature
        self.status = status
        self.lastUpdated = lastUpdated
        self.officialURLString = officialURLString
    }

    /// A short designation for the dossier — its document type when known, else
    /// the bare slug.
    var designation: String {
        documentType?.nonEmptyOrNil?.capitalizedFirst ?? "Dossier \(dossierID)"
    }

    /// A short status line for a feed row, e.g. "Projet de loi · adopté".
    var statusDescription: String {
        let detail = status?.nonEmptyOrNil
        guard let detail else { return designation }
        return "\(designation) · \(detail)"
    }

    /// The dossier's canonical page — the Assemblée nationale URL when supplied,
    /// otherwise its `nosdeputes.fr` page.
    var publicURL: URL? {
        if let official = officialURLString?.nonEmptyOrNil, let url = URL(string: official) {
            return url
        }
        return URL(string: "https://www.nosdeputes.fr/dossier/\(dossierID)")
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The string with its first character upper-cased, the rest untouched
    /// (unlike `capitalized`, which lower-cases the remainder).
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
