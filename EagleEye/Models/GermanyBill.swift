//
//  GermanyBill.swift
//  EagleEye
//
//  A legislative process (Vorgang) before the Bundestag, as reported by the DIP
//  API's `/vorgang` endpoint. Kept as its own model rather than folded into
//  `Bill` / `UKBill` / `CanadaBill` / `IrelandBill`: DIP identifies a process by
//  an opaque string id, uses its own German status vocabulary
//  ("Beratungsstand"), records who brought it as a free-text "Initiative"
//  ("Bundesregierung", "Fraktion(en)", "Bundesrat"), and carries none of the
//  Congress.gov identifiers `Bill` is built around — the same reasoning that
//  kept `StateBill`, `UKBill`, `CanadaBill`, and `IrelandBill` separate.
//
//  Scaffolding for the "implement Politica for Germany" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// A legislative process moving through (or already concluded by) the Bundestag.
///
/// DIP models legislation as a "Vorgang" — a process that groups every step,
/// document, and activity for one piece of business. This maps a
/// `vorgangstyp == "Gesetzgebung"` process onto the app's bill primitive.
struct GermanyBill: Identifiable, Codable, Hashable {
    let id: UUID
    /// DIP's identifier for the process, e.g. "296136". A process is identified
    /// by this alone.
    let dipID: String
    /// The process title, e.g. "Gesetz zur Änderung des Klimaschutzgesetzes".
    let title: String
    /// The DIP "abstract", when present — a short plain-language description of
    /// what the process is about. Callers treat it as the summary.
    let summary: String?
    /// The current deliberation status (Beratungsstand) in DIP's own wording,
    /// e.g. "Überwiesen", "Dem Bundesrat zugeleitet", "Verkündet". `nil` when
    /// DIP doesn't report one.
    let beratungsstand: String?
    /// The process type, e.g. "Gesetzgebung", "Antrag". Retained so a feed can
    /// filter to legislation.
    let vorgangstyp: String?
    /// Who initiated the process, e.g. "Bundesregierung", "Fraktion BÜNDNIS
    /// 90/DIE GRÜNEN", "Bundesrat". DIP can list more than one; this joins them.
    let initiative: String?
    /// The subject areas (Sachgebiete) DIP tags the process with.
    let sachgebiete: [String]
    /// The electoral term the process belongs to, e.g. 21.
    let wahlperiode: Int?
    /// Whether the resulting law has been promulgated (a "verkuendung" record
    /// exists) — the German equivalent of royal assent / an act being made.
    let isEnacted: Bool
    /// The date DIP records for the process (typically its first step).
    let date: Date?
    /// The date of the most recent update to the process's record.
    let lastUpdated: Date?

    init(
        id: UUID = UUID(),
        dipID: String,
        title: String,
        summary: String? = nil,
        beratungsstand: String? = nil,
        vorgangstyp: String? = nil,
        initiative: String? = nil,
        sachgebiete: [String] = [],
        wahlperiode: Int? = nil,
        isEnacted: Bool = false,
        date: Date? = nil,
        lastUpdated: Date? = nil
    ) {
        self.id = id
        self.dipID = dipID
        self.title = title
        self.summary = summary
        self.beratungsstand = beratungsstand
        self.vorgangstyp = vorgangstyp
        self.initiative = initiative
        self.sachgebiete = sachgebiete
        self.wahlperiode = wahlperiode
        self.isEnacted = isEnacted
        self.date = date
        self.lastUpdated = lastUpdated
    }

    /// The process's public page on `dip.bundestag.de`, shared from the detail
    /// screen.
    var publicURL: URL? {
        URL(string: "https://dip.bundestag.de/vorgang/\(dipID)")
    }

    /// A short status line for a feed row, e.g. "Verkündet" or
    /// "Bundesregierung · Überwiesen".
    var statusDescription: String {
        if isEnacted { return "Verkündet" }
        let stage = beratungsstand ?? "In Beratung"
        if let initiative, !initiative.isEmpty {
            return "\(initiative) · \(stage)"
        }
        return stage
    }
}
