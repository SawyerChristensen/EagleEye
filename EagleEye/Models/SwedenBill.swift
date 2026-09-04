//
//  SwedenBill.swift
//  EagleEye
//
//  A legislative document before the Riksdag, as reported by the open-data API's
//  `/dokumentlista/` endpoint filtered to `doktyp=prop` (regeringsproposition —
//  a government bill). Kept as its own model rather than folded into `Bill` /
//  `UKBill` / `CanadaBill` / `IrelandBill` / `GermanyBill` / `BrazilBill` /
//  `NetherlandsBill`: the Riksdag identifies a document by a `dok_id`, cites it
//  as `Prop. 2025/26:100` (riksmöte + running number), routes it to a committee
//  (`organ`, e.g. "FiU"), and uses its own Swedish document/status vocabulary —
//  none of the Congress.gov identifiers `Bill` is built around — the same
//  reasoning that kept `StateBill` and the other national bill models separate.
//
//  Scaffolding for the "implement Politica for Sweden" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A legislative document (primarily a regeringsproposition — government bill)
/// moving through the Riksdag. The app's bill primitive maps onto one
/// `/dokumentlista/` row.
struct SwedenBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Riksdag's document identifier (`dok_id`, e.g. "HB03100"). A document
    /// is fetched by this alone.
    let documentID: String
    /// The document's title (`titel`), used as the summary/heading line.
    let title: String
    /// The document's subtitle (`undertitel`), e.g. "Regeringen överlämnar denna
    /// proposition till riksdagen", when present.
    let subtitle: String?
    /// A short plain-language blurb (`summary`, else `notis`), when the API
    /// supplies one.
    let summary: String?
    /// The riksmöte (parliamentary year) the document belongs to (`rm`), e.g.
    /// "2025/26".
    let parliamentaryYear: String?
    /// The running number within the riksmöte (`beteckning`), e.g. "100".
    let number: String?
    /// The document type in the API's own wording (`dokumentnamn`), e.g.
    /// "Proposition", "Motion".
    let documentType: String?
    /// The abbreviated preparing committee (`organ`), e.g. "FiU", "SkU", when
    /// assigned.
    let committee: String?
    /// The document's status text (`status`), when the API reports one.
    let status: String?
    /// The `doktyp` code (`prop`, `mot`, …) used to build the citation prefix.
    let documentKind: String?
    /// The publication / decision date (`datum`).
    let date: Date?
    /// The document's HTML page URL (`dokument_url_html`) as an absolute string;
    /// the API returns it protocol-relative and the service normalises it.
    let htmlURLString: String?

    init(
        id: UUID = UUID(),
        documentID: String,
        title: String,
        subtitle: String? = nil,
        summary: String? = nil,
        parliamentaryYear: String? = nil,
        number: String? = nil,
        documentType: String? = nil,
        committee: String? = nil,
        status: String? = nil,
        documentKind: String? = nil,
        date: Date? = nil,
        htmlURLString: String? = nil
    ) {
        self.id = id
        self.documentID = documentID
        self.title = title
        self.subtitle = subtitle
        self.summary = summary
        self.parliamentaryYear = parliamentaryYear
        self.number = number
        self.documentType = documentType
        self.committee = committee
        self.status = status
        self.documentKind = documentKind
        self.date = date
        self.htmlURLString = htmlURLString
    }

    /// The Swedish citation for the document, e.g. "Prop. 2025/26:100" for a
    /// government bill, "Mot. 2025/26:42" for a motion, falling back to the raw
    /// `dok_id` when the pieces aren't all present.
    var designation: String {
        let prefix: String
        switch documentKind?.lowercased() {
        case "prop": prefix = "Prop."
        case "mot": prefix = "Mot."
        case "bet": prefix = "Bet."
        case "skr": prefix = "Skr."
        default: prefix = documentType ?? "Dok."
        }
        if let parliamentaryYear, let number, !parliamentaryYear.isEmpty, !number.isEmpty {
            return "\(prefix) \(parliamentaryYear):\(number)"
        }
        return documentID
    }

    /// A short status line for a feed row, e.g. "Prop. 2025/26:100 · FiU".
    var statusDescription: String {
        let detail = status?.nonEmptyOrNil ?? committee?.nonEmptyOrNil
        guard let detail else { return designation }
        return "\(designation) · \(detail)"
    }

    /// The document's page on data.riksdagen.se.
    var publicURL: URL? {
        if let htmlURLString, let url = URL(string: htmlURLString) { return url }
        return URL(string: "https://data.riksdagen.se/dokument/\(documentID)")
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
