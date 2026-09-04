//
//  BundestagParliamentService.swift
//  EagleEye
//
//  A thin client for the Bundestag (German federal parliament) via the official
//  DIP API (`search.dip.bundestag.de/api/v1`), mirroring how `CongressService`
//  consumes Congress.gov and how `UKParliamentService` / `CanadaParliamentService`
//  / `OireachtasService` / `AustraliaParliamentService` consume their national
//  sources.
//
//  DIP ("Dokumentations- und Informationssystem für Parlamentsmaterialien") is
//  the Bundestag's own open-data portal. One JSON API covers most of what the
//  app needs:
//
//    • /person   — MdBs (members), their Fraktion, Bundesland, Wahlkreis number
//    • /vorgang  — legislative processes: title, abstract, status, initiative
//    • /vorgang/{id} — one process in full
//
//  ---------------------------------------------------------------------------
//  API key
//  ---------------------------------------------------------------------------
//  DIP requires an API key, but — unlike TheyVoteForYou's per-user key — the
//  Bundestag publishes a single *public* key in the DIP API documentation
//  (https://dip.bundestag.de/über-dip/hilfe/api) that everyone may use; it is
//  rotated roughly yearly. This client resolves a key the same way
//  `AustraliaParliamentService` does (env var → `Secrets.plist` pool →
//  Info.plist), and without one the member/bill calls throw `.missingAPIKey`
//  and the eventual UI shows an empty state rather than crashing. To supply
//  one, add a `BundestagDIPAPIKey` entry to `Secrets.plist` (the current public
//  key from the docs works), or set `BUNDESTAG_DIP_API_KEY` in the scheme.
//
//  ---------------------------------------------------------------------------
//  Roll-call votes: no per-member source
//  ---------------------------------------------------------------------------
//  DIP records that a "namentliche Abstimmung" happened but not the per-member
//  Ja/Nein/Enthalten breakdown — that is published only as one XLSX file per
//  vote on bundestag.de with no machine-readable index. So `recentVotes(...)`
//  throws `.votesSourceUnavailable` (see `GermanyVote.swift`).
//
//  NOTE: the DIP `/person` and `/vorgang` response shapes below were verified
//  against live responses on 2026-09-03 (public DIP key, Wahlperiode 21) and
//  corrected. Key findings, reflected in the DTOs / mapping:
//
//    • `/person` puts `funktion` and `fraktion` at the TOP level as string
//      arrays — not nested inside `person_roles`, which only carries stale
//      historical/secondary roles. The roster filter keys off the top-level
//      `funktion` array containing "MdB".
//    • `/person` publishes NO Wahlkreis number and NO Bundesland for MdBs. It
//      carries a sparse `wahlkreiszusatz` place-name (a namesake-disambiguation
//      field, present for only a handful of members) → `GermanyMember.wahlkreis`.
//    • Members tagged with a government office instead of "MdB" (the Chancellor,
//      federal ministers, the Bundestag presidium) are omitted from the roster —
//      their DIP rows carry no Wahlperiode-21 Fraktion, so including them would
//      show "Fraktionslos". ~588 of the 630 seats resolve; a later enrichment
//      pass could re-add the front bench.
//    • `/vorgang` matched the modelled shape (top-level `wahlperiode` Int, bare
//      `datum`, offset `aktualisiert`, a `verkuendung` array once promulgated).
//
//  Scaffolding for the "implement Politica for Germany" expansion; nothing wires
//  these methods into the UI yet.
//

import Foundation

/// Loads members and legislative processes for the German Bundestag.
struct BundestagParliamentService {
    /// Placeholder used when no real DIP key has been configured.
    static let apiKeyPlaceholder = "YOUR_BUNDESTAG_DIP_API_KEY"

    /// The electoral term of the Bundestag elected on 23 February 2025.
    static let currentWahlperiode = 21

    var apiKey: String = BundestagParliamentService.configuredAPIKey
    var session: URLSession = NetworkingSession.shared

    private static let base = "https://search.dip.bundestag.de/api/v1"

    enum ServiceError: LocalizedError, LegislatureLoadDiagnosable {
        case missingAPIKey
        case votesSourceUnavailable
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "No Bundestag DIP API key configured."
            case .votesSourceUnavailable:
                "The DIP API does not expose per-member Bundestag roll-call results."
            case .badURL:
                "Could not build a Bundestag DIP API request."
            case .badResponse(let code):
                "The Bundestag DIP API returned HTTP \(code)."
            case .decodeFailed:
                "The Bundestag DIP API returned an unexpected response."
            }
        }

        /// `LegislatureLoadDiagnosable` — lets `LegislatureListStore` word a
        /// keyless build's empty roster / feed as "needs an API key" rather than
        /// "No members found".
        var isMissingAPIKey: Bool {
            if case .missingAPIKey = self { true } else { false }
        }
    }

    // MARK: - Members

    /// The sitting members of the Bundestag for the given electoral term, sorted
    /// by surname.
    ///
    /// DIP's `/person` endpoint pages through a `cursor`; this follows the
    /// cursor until it stops advancing, then keeps the persons whose top-level
    /// `funktion` array contains "MdB".
    func currentMembers(wahlperiode: Int = BundestagParliamentService.currentWahlperiode) async throws -> [GermanyMember] {
        try requireKey()

        var cursor: String?
        var seenCursors = Set<String>()
        var members: [GermanyMember] = []

        // DIP caps a response at 100 documents; ~630 MdBs plus historical rows
        // means a handful of pages. Cap the loop defensively.
        for _ in 0..<40 {
            var items = [
                URLQueryItem(name: "apikey", value: apiKey),
                URLQueryItem(name: "f.wahlperiode", value: String(wahlperiode)),
                URLQueryItem(name: "f.zuordnung", value: "BT"),
            ]
            if let cursor { items.append(URLQueryItem(name: "cursor", value: cursor)) }

            var components = URLComponents(string: "\(Self.base)/person")!
            components.queryItems = items

            let payload = try await fetch(DIPListResponse<DIPPersonDTO>.self, url: components.url)
            members += payload.documents.compactMap { GermanyMember(dto: $0, wahlperiode: wahlperiode) }

            guard let next = payload.cursor, next != cursor, !seenCursors.contains(next),
                  !payload.documents.isEmpty else { break }
            seenCursors.insert(next)
            cursor = next
        }

        // A person can appear once per term they served; keep the row for the
        // requested term and de-duplicate on the DIP id.
        var byID: [String: GermanyMember] = [:]
        for member in members where byID[member.dipID] == nil {
            byID[member.dipID] = member
        }

        return byID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// The sitting member whose Wahlkreis matches `name` (case/diacritic/dash
    /// insensitive), or `nil` if none is on record. DIP's `/person` endpoint has
    /// no per-Wahlkreis filter — and populates the Wahlkreis name only sparsely
    /// (see `GermanyMember.wahlkreis`) — so this scans the roster and will miss
    /// most constituencies until a richer source backs the lookup. A later
    /// map/boundary subtask is expected to pass the Bundeswahlleiterin Wahlkreis
    /// name here.
    func member(forWahlkreis name: String,
                wahlperiode: Int = BundestagParliamentService.currentWahlperiode) async throws -> GermanyMember? {
        let key = Self.normalizeWahlkreis(name)
        guard !key.isEmpty else { return nil }
        return try await currentMembers(wahlperiode: wahlperiode).first {
            ($0.wahlkreis.map(Self.normalizeWahlkreis) ?? "") == key
        }
    }

    /// Folds case, diacritics and dashes so "Altötting" / "Altoetting" /
    /// "Alt-Oetting" compare equal, mirroring `OireachtasService`'s constituency
    /// normalization.
    static func normalizeWahlkreis(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
    }

    // MARK: - Bills (legislative processes)

    /// The most recently updated legislative processes ("Gesetzgebung"
    /// Vorgänge) in the given term, most-recent first.
    ///
    /// - Parameter limit: how many processes to keep after sorting.
    func recentBills(limit: Int = 40,
                     wahlperiode: Int = BundestagParliamentService.currentWahlperiode) async throws -> [GermanyBill] {
        try requireKey()

        var components = URLComponents(string: "\(Self.base)/vorgang")!
        components.queryItems = [
            URLQueryItem(name: "apikey", value: apiKey),
            URLQueryItem(name: "f.wahlperiode", value: String(wahlperiode)),
            URLQueryItem(name: "f.vorgangstyp", value: "Gesetzgebung"),
        ]

        let payload = try await fetch(DIPListResponse<DIPVorgangDTO>.self, url: components.url)
        let bills = payload.documents.compactMap { GermanyBill(dto: $0) }
        let sorted = bills.sorted { ($0.lastUpdated ?? .distantPast) > ($1.lastUpdated ?? .distantPast) }
        return Array(sorted.prefix(limit))
    }

    /// Full detail for one legislative process, identified by its DIP id.
    func billDetail(id: String) async throws -> GermanyBill {
        try requireKey()

        var components = URLComponents(string: "\(Self.base)/vorgang/\(id)")!
        components.queryItems = [URLQueryItem(name: "apikey", value: apiKey)]

        let dto = try await fetch(DIPVorgangDTO.self, url: components.url)
        guard let bill = GermanyBill(dto: dto) else { throw ServiceError.decodeFailed }
        return bill
    }

    // MARK: - Roll-call votes

    /// Always throws `.votesSourceUnavailable`: DIP publishes no per-member
    /// Bundestag roll-call breakdown (see `GermanyVote.swift`). Kept so the
    /// eventual UI has a call to make and shows its error state; swap the body
    /// when a viable source turns up.
    ///
    /// - Parameter limit: unused; retained so a real implementation keeps the
    ///   same signature.
    func recentVotes(limit: Int = 40,
                     wahlperiode: Int = BundestagParliamentService.currentWahlperiode) async throws -> [GermanyVote] {
        throw ServiceError.votesSourceUnavailable
    }

    // MARK: - Request plumbing

    private func requireKey() throws {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }
    }

    /// Performs a GET and decodes the JSON body, mirroring
    /// `OireachtasService.fetch(_:url:)`.
    private func fetch<T: Decodable>(_ type: T.Type, url: URL?) async throws -> T {
        guard let url else { throw ServiceError.badURL }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ServiceError.decodeFailed
        }
    }

    // MARK: - API key resolution

    /// Resolves the API key the same way `AustraliaParliamentService.configuredAPIKey`
    /// does: an env var, then a key pool drawn from `Secrets.plist` (or
    /// Info.plist), randomly assigned per install. Falls back to the
    /// placeholder, which keeps the member / bill calls throwing
    /// `.missingAPIKey` rather than hitting DIP unauthenticated.
    static var configuredAPIKey: String {
        if let env = ProcessInfo.processInfo.environment["BUNDESTAG_DIP_API_KEY"], !env.isEmpty {
            return env
        }
        let pool = APIKeyPool.keys(forKey: "BundestagDIPAPIKey", placeholder: apiKeyPlaceholder)
        if let key = APIKeyPool.assignedKey(from: pool, persistenceKey: "apiKeyPool.bundestagDIP") {
            return key
        }
        return apiKeyPlaceholder
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `OireachtasService` / `AustraliaParliamentService`: the DTOs stay
// file-private, but the decode + mapping path each endpoint runs is reachable
// from `BundestagParliamentServiceTests` without a live network fixture.
// Malformed input yields an empty array / `nil` rather than throwing, so one
// bad page can't crash a caller. (No votes seam — there is no per-member votes
// source; see `GermanyVote.swift`.)

extension BundestagParliamentService {
    /// Decodes a `/person` page into roster rows for the given term, matching
    /// what `currentMembers(wahlperiode:)` maps each page through.
    static func decodeMembers(_ data: Data, wahlperiode: Int) -> [GermanyMember] {
        guard let payload = try? JSONDecoder().decode(DIPListResponse<DIPPersonDTO>.self, from: data) else { return [] }
        return payload.documents.compactMap { GermanyMember(dto: $0, wahlperiode: wahlperiode) }
    }

    /// Decodes a `/vorgang` list page into feed rows (without the recency sort /
    /// limit `recentBills(limit:)` then applies).
    static func decodeBills(_ data: Data) -> [GermanyBill] {
        guard let payload = try? JSONDecoder().decode(DIPListResponse<DIPVorgangDTO>.self, from: data) else { return [] }
        return payload.documents.compactMap { GermanyBill(dto: $0) }
    }

    /// Decodes a `/vorgang/{id}` response into a single process.
    static func decodeBillDetail(_ data: Data) -> GermanyBill? {
        guard let dto = try? JSONDecoder().decode(DIPVorgangDTO.self, from: data) else { return nil }
        return GermanyBill(dto: dto)
    }
}

// MARK: - Date parsing

/// DIP timestamps are ISO-8601 with a numeric offset
/// (e.g. "2025-06-01T09:00:00+02:00"); some fields carry a bare "yyyy-MM-dd".
/// This tries both and returns `nil` rather than throwing so one odd row can't
/// fail a page.
enum BundestagDate {
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Berlin")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let isoFractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parse(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.count == 10, let day = dayFormatter.date(from: raw) { return day }
        if let stamp = isoFormatter.date(from: raw) { return stamp }
        if let stamp = isoFractionalFormatter.date(from: raw) { return stamp }
        return nil
    }
}

// MARK: - Wire format
//
// All DTOs are `DIP`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. Every field is optional
// so a schema addition on DIP's end can't break decoding. DIP wraps a list in
// `{ "numFound": N, "documents": [ … ], "cursor": "…" }`.

private struct DIPListResponse<Document: Decodable>: Decodable {
    let numFound: Int?
    let documents: [Document]
    let cursor: String?
}

// MARK: Persons
//
// DIP `/person` documents carry the current-term role data at the TOP level:
// `funktion` and `fraktion` are string arrays (a person can hold more than one),
// `wahlkreiszusatz` is a sparse constituency place-name. The `person_roles`
// array holds only stale historical/secondary roles and is intentionally not
// decoded.

private struct DIPPersonDTO: Decodable {
    let id: String?
    let nachname: String?
    let vorname: String?
    let namenszusatz: String?
    let titel: String?
    let funktion: [String]?
    let fraktion: [String]?
    let wahlkreiszusatz: String?
    let wahlperiode: [Int]?
    let aktualisiert: String?
}

// MARK: Vorgänge (legislative processes)

private struct DIPVorgangDTO: Decodable {
    let id: String?
    let titel: String?
    let abstract: String?
    let beratungsstand: String?
    let vorgangstyp: String?
    let initiative: [String]?
    let sachgebiet: [String]?
    let wahlperiode: Int?
    let datum: String?
    let aktualisiert: String?
    let verkuendung: [DIPVerkuendungDTO]?
}

private struct DIPVerkuendungDTO: Decodable {
    let verkuendungsdatum: String?
    let fundstelle: String?
}

// MARK: - Mapping

private extension GermanyMember {
    /// - Parameter wahlperiode: the term the roster was fetched for (already the
    ///   `f.wahlperiode` filter of the request); recorded on the row.
    /// - Returns: `nil` when the person's top-level `funktion` array doesn't
    ///   contain "MdB", or the row is missing the fields a roster entry needs.
    init?(dto: DIPPersonDTO, wahlperiode: Int) {
        guard let id = dto.id, !id.isEmpty else { return nil }

        // Keep only persons whose top-level `funktion` marks them a sitting MdB;
        // the `/person` feed for `f.zuordnung=BT` also carries Bundesrat
        // delegates, the Chancellor, ministers and other officials.
        let functions = dto.funktion ?? []
        guard functions.contains(where: { $0.caseInsensitiveCompare("MdB") == .orderedSame }) else {
            return nil
        }

        let name = Self.assembleName(vorname: dto.vorname,
                                     namenszusatz: dto.namenszusatz,
                                     nachname: dto.nachname,
                                     fallback: dto.titel)
        guard let name, !name.isEmpty else { return nil }

        self.init(
            name: name,
            fraktion: (dto.fraktion ?? []).first { !$0.isEmpty } ?? "Fraktionslos",
            bundesland: nil,
            wahlkreis: dto.wahlkreiszusatz.flatMap { $0.isEmpty ? nil : $0 },
            wahlperiode: wahlperiode,
            dipID: id
        )
    }

    /// Builds "Vorname [Namenszusatz] Nachname"; falls back to the name part of
    /// DIP's `titel` ("Vorname Nachname, MdB, Fraktion" → "Vorname Nachname").
    static func assembleName(vorname: String?, namenszusatz: String?, nachname: String?, fallback: String?) -> String? {
        let parts = [vorname, namenszusatz, nachname]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !parts.isEmpty { return parts.joined(separator: " ") }

        guard let fallback = fallback?.trimmingCharacters(in: .whitespaces), !fallback.isEmpty else { return nil }
        // DIP's `titel` leads with the person's name, then comma-separated
        // office / Fraktion — keep the leading name.
        return fallback.split(separator: ",", maxSplits: 1)
            .first
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }
            ?? fallback
    }
}

private extension GermanyBill {
    init?(dto: DIPVorgangDTO) {
        guard let id = dto.id, !id.isEmpty,
              let rawTitle = dto.titel?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawTitle.isEmpty else { return nil }

        let initiative = (dto.initiative ?? [])
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        let verkuendet = !(dto.verkuendung ?? []).isEmpty

        self.init(
            dipID: id,
            title: rawTitle,
            summary: dto.abstract.flatMap { s in
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : t
            },
            beratungsstand: dto.beratungsstand.flatMap { $0.isEmpty ? nil : $0 },
            vorgangstyp: dto.vorgangstyp.flatMap { $0.isEmpty ? nil : $0 },
            initiative: initiative.isEmpty ? nil : initiative,
            sachgebiete: (dto.sachgebiet ?? []).filter { !$0.isEmpty },
            wahlperiode: dto.wahlperiode,
            isEnacted: verkuendet,
            date: BundestagDate.parse(dto.datum),
            lastUpdated: BundestagDate.parse(dto.aktualisiert)
        )
    }
}
