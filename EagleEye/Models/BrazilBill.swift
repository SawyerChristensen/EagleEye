//
//  BrazilBill.swift
//  EagleEye
//
//  A legislative proposal (proposição) before the Câmara dos Deputados, as
//  reported by the open-data API's `/proposicoes` endpoint. Kept as its own
//  model rather than folded into `Bill` / `UKBill` / `CanadaBill` / `IrelandBill`
//  / `GermanyBill`: the Câmara identifies a proposal by an opaque integer id and
//  a `TIPO NÚMERO/ANO` triple (e.g. "PL 1234/2025"), uses its own Portuguese
//  status vocabulary ("descricaoSituacao" / "descricaoTramitacao"), and carries
//  none of the Congress.gov identifiers `Bill` is built around — the same
//  reasoning that kept `StateBill`, `UKBill`, `CanadaBill`, `IrelandBill`, and
//  `GermanyBill` separate.
//
//  Scaffolding for the "implement Politica for Brazil" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A legislative proposal moving through (or already concluded by) the Câmara
/// dos Deputados.
///
/// The app's bill primitive maps onto a "proposição" of a legislative type —
/// `PL` (projeto de lei), `PLP` (projeto de lei complementar), `PEC` (proposta
/// de emenda à Constituição), `MPV` (medida provisória), etc.
struct BrazilBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Câmara's integer identifier for the proposal, e.g. "2390000". A
    /// proposal is fetched by this alone. Stored as a string for parity with the
    /// other legislature bill models.
    let camaraID: String
    /// The proposal type sigla, e.g. "PL", "PLP", "PEC", "MPV".
    let type: String
    /// The proposal number within its type and year, e.g. 1234.
    let number: Int?
    /// The year the proposal was presented, e.g. 2025.
    let year: Int?
    /// The "ementa" — the official one-paragraph statement of what the proposal
    /// does. Callers treat it as the title/summary line.
    let summary: String
    /// A longer "ementa detalhada", when the detail endpoint supplies one.
    let detailedSummary: String?
    /// The current procedural situation in the Câmara's own wording, e.g.
    /// "Aguardando Designação de Relator", "Transformado em Norma Jurídica".
    /// `nil` when the list endpoint (which omits status) is the only source.
    let situation: String?
    /// The most recent tramitação step description, when known.
    let lastStep: String?
    /// The date the proposal was presented.
    let presentedOn: Date?
    /// The timestamp of the most recent status update, used for recency sorting.
    let lastUpdated: Date?

    init(
        id: UUID = UUID(),
        camaraID: String,
        type: String,
        number: Int? = nil,
        year: Int? = nil,
        summary: String,
        detailedSummary: String? = nil,
        situation: String? = nil,
        lastStep: String? = nil,
        presentedOn: Date? = nil,
        lastUpdated: Date? = nil
    ) {
        self.id = id
        self.camaraID = camaraID
        self.type = type
        self.number = number
        self.year = year
        self.summary = summary
        self.detailedSummary = detailedSummary
        self.situation = situation
        self.lastStep = lastStep
        self.presentedOn = presentedOn
        self.lastUpdated = lastUpdated
    }

    /// A short human label for the proposal, e.g. "PL 1234/2025".
    var designation: String {
        var label = type
        if let number { label += " \(number)" }
        if let year { label += "/\(year)" }
        return label
    }

    /// Whether the proposal has become law ("Transformado em Norma Jurídica").
    var isEnacted: Bool {
        (situation ?? "").localizedCaseInsensitiveContains("norma jurídica")
    }

    /// The proposal's public page on the Câmara portal, shared from the detail
    /// screen.
    var publicURL: URL? {
        URL(string: "https://www.camara.leg.br/proposicoesWeb/fichadetramitacao?idProposicao=\(camaraID)")
    }

    /// A short status line for a feed row, e.g. "PL 1234/2025 · Aguardando
    /// Designação de Relator".
    var statusDescription: String {
        guard let situation, !situation.isEmpty else { return designation }
        return "\(designation) · \(situation)"
    }
}
