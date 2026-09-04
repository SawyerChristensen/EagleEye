//
//  NorwayBill.swift
//  EagleEye
//
//  A case before the Storting (a `sak`), as reported by the open-data API's
//  `/eksport/saker` list and `/eksport/sak` detail endpoints. Kept as its own
//  model rather than folded into `Bill` / `UKBill` / `CanadaBill` / `IrelandBill`
//  / `GermanyBill` / `BrazilBill` / `NetherlandsBill` / `SwedenBill`: the
//  Storting identifies a case by a numeric `id`, cites it by a `henvisning`
//  reference (e.g. "Prop. 1 S (2024–2025)"), routes it to a `komite`, tracks a
//  Norwegian document-group / status vocabulary (`proposisjon` /
//  `representantforslag` / `melding` / `innstilling`; `mottatt` / `til_behandling`
//  / `behandlet` / `trukket` / `bortfalt`), and buckets it by parliamentary
//  session (`2024-2025`) — none of the Congress.gov identifiers `Bill` is built
//  around — the same reasoning that kept `StateBill` and the other national bill
//  models separate.
//
//  Scaffolding for the "implement Politica for Norway" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A case (`sak`) moving through the Storting. The app's bill primitive maps
/// onto one `/eksport/saker` row.
struct NorwayBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Storting's numeric case identifier (`id`), stringified. A case is
    /// fetched by this alone (`/eksport/sak?sakid=…`).
    let caseID: String
    /// The case's full title (`tittel`), used as the summary/heading line.
    let title: String
    /// The case's short title (`korttittel`), when it differs from `title`.
    let shortTitle: String?
    /// A short explanatory blurb (`parentestekst`), when the API supplies one.
    let summary: String?
    /// The citation reference (`henvisning`), e.g. "Prop. 1 S (2024–2025)",
    /// "Innst. 2 S (2024–2025)", when assigned.
    let reference: String?
    /// The parliamentary session the case belongs to (`behandlet_sesjon_id`,
    /// else the requested session), e.g. "2024-2025".
    let session: String?
    /// The case type in the API's own wording (`type`), e.g. "budsjett",
    /// "lovsak", "alminneligsak".
    let caseType: String?
    /// The document group (`dokumentgruppe`), e.g. "proposisjon",
    /// "representantforslag", "melding", when reported.
    let documentGroup: String?
    /// The preparing committee (`komite.navn`), e.g. "Finanskomiteen", when
    /// assigned.
    let committee: String?
    /// The case's status text (`status`), e.g. "mottatt", "til_behandling",
    /// "behandlet", "trukket", "bortfalt".
    let status: String?
    /// When the case was last updated (`sist_oppdatert_dato`).
    let lastUpdated: Date?

    init(
        id: UUID = UUID(),
        caseID: String,
        title: String,
        shortTitle: String? = nil,
        summary: String? = nil,
        reference: String? = nil,
        session: String? = nil,
        caseType: String? = nil,
        documentGroup: String? = nil,
        committee: String? = nil,
        status: String? = nil,
        lastUpdated: Date? = nil
    ) {
        self.id = id
        self.caseID = caseID
        self.title = title
        self.shortTitle = shortTitle
        self.summary = summary
        self.reference = reference
        self.session = session
        self.caseType = caseType
        self.documentGroup = documentGroup
        self.committee = committee
        self.status = status
        self.lastUpdated = lastUpdated
    }

    /// The Norwegian citation for the case, e.g. "Prop. 1 S (2024–2025)", falling
    /// back to "Sak <id>" when the reference isn't present.
    var designation: String {
        reference?.nonEmptyOrNil ?? "Sak \(caseID)"
    }

    /// A short status line for a feed row, e.g. "Prop. 1 S (2024–2025) ·
    /// Finanskomiteen".
    var statusDescription: String {
        let detail = NorwayBill.humanStatus(status) ?? committee?.nonEmptyOrNil
        guard let detail else { return designation }
        return "\(designation) · \(detail)"
    }

    /// The case's page on stortinget.no, addressed by the same `p` id the
    /// open-data API uses.
    var publicURL: URL? {
        var components = URLComponents(
            string: "https://www.stortinget.no/no/Saker-og-publikasjoner/Saker/Sak/"
        )
        components?.queryItems = [URLQueryItem(name: "p", value: caseID)]
        return components?.url
    }

    /// The API reports `status` as a lowercase token (`til_behandling`); this
    /// turns the ones the feed shows into readable Norwegian.
    static func humanStatus(_ raw: String?) -> String? {
        guard let raw = raw?.nonEmptyOrNil?.lowercased() else { return nil }
        switch raw {
        case "mottatt": return "Mottatt"
        case "til_behandling": return "Til behandling"
        case "behandlet": return "Behandlet"
        case "trukket": return "Trukket"
        case "bortfalt": return "Bortfalt"
        default:
            return raw.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
