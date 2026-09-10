//
//  AssembleeNationaleService.swift
//  EagleEye
//
//  A thin client for the Assemblée nationale (the lower house of France's
//  bicameral Parlement) via the keyless `nosdeputes.fr` REST wrapper (Regards
//  Citoyens) over the Assemblée nationale open data, mirroring how
//  `StortingService` / `RiksdagService` / `TweedeKamerService` /
//  `BrazilCongressService` / `OireachtasService` consume their national sources.
//  The wrapper is keyless (no key plumbing, like the UK / Ireland / Brazil /
//  Dutch / Swedish / Norwegian clients) and returns JSON on the `…/json` path
//  suffix.
//
//  ---------------------------------------------------------------------------
//  Endpoints used
//  ---------------------------------------------------------------------------
//    • /deputes/enmandat/json          — the sitting roster. `{ deputes: [ {
//                                        depute: {…} }, … ] }`; each `depute`
//                                        carries `id`, `nom`, `nom_de_famille`,
//                                        `prenom`, `sexe` ("H"/"F"),
//                                        `date_naissance`, `num_deptmt`,
//                                        `nom_circo`, `num_circo`,
//                                        `groupe_sigle`, `parti_ratt_financier`,
//                                        `profession`, `slug` — flat, with no
//                                        nested `groupe` object on this
//                                        endpoint.
//    • /{slug}/json                    — one député in full (`{ depute: {…} }`),
//                                        additionally carrying a nested `groupe`
//                                        object shaped `{ organisme, fonction,
//                                        debut_fonction }` (the group's full
//                                        name, the member's role in it, and
//                                        when that role began) — not `{ nom,
//                                        acronyme }` as the unverified
//                                        scaffold assumed.
//    • /{legislature}/dossiers/date/json
//                                      — legislative dossiers for one
//                                        législature, most-recent first. `{
//                                        sections: [ { section: {…} }, … ] }`;
//                                        each `section` carries `id`,
//                                        `id_dossier_institution` (a readable
//                                        slug when the Assemblée's own site has
//                                        one attached), `titre`, `min_date` /
//                                        `max_date`, `nb_interventions`, and
//                                        `url_institution`. No document-type /
//                                        status / summary fields exist here —
//                                        nosdeputes.fr tracks a dossier as a
//                                        bundle of `seances`, not a bill's
//                                        legislative stage.
//    • /{legislature}/dossier/{id}/json
//                                      — one dossier in full (`{ section: {…}
//                                        } }`); `{id}` accepts either the
//                                        numeric `id` or the readable
//                                        `id_dossier_institution`.
//    • /{legislature}/scrutins/json    — recorded votes for one législature.
//                                        `{ scrutins: [ { scrutin: {…} }, … ]
//                                        }`: `numero`, `date`, `titre`, `sort`,
//                                        `type`, `demandeurs` (an array of `{
//                                        demandeur }` rows, not a single
//                                        string), `nombre_pours` /
//                                        `nombre_contres` /
//                                        `nombre_abstentions`. There is no
//                                        aggregate non-voter count.
//    • /{legislature}/scrutin/{numero}/json
//                                      — documented as one scrutin's per-deputy
//                                        roll (`{ scrutin: { …, votes: { pour,
//                                        contre, abstention, nonvotant } } }`)
//                                        but returned HTTP 500 for every
//                                        `{numero}` tried against législature
//                                        16 during live verification — see the
//                                        note below.
//
//  `{legislature}` is the Assemblée's numbered term (an integer path segment,
//  e.g. `16`); `Self.currentLegislature` pins it — see that constant's comment.
//
//  ---------------------------------------------------------------------------
//  Scope
//  ---------------------------------------------------------------------------
//  France is bicameral; the Sénat is a deferred upper chamber — like
//  `OireachtasService` (Seanad), `BundestagParliamentService` (Bundesrat),
//  `BrazilCongressService` (Senado), and `TweedeKamerService` (Eerste Kamer).
//
//  France records a formal abstention (and a "non-votant" bucket), unlike the
//  Storting's for / against / absent — see `FranceVotePosition`.
//
//  ---------------------------------------------------------------------------
//  Live-verified 2026-09-04
//  ---------------------------------------------------------------------------
//  Reconciled the `AN*DTO`s below against real `nosdeputes.fr` responses.
//  Findings, beyond the per-endpoint notes above:
//
//    • `/deputes/enmandat/json` (the "in mandate" roster) returned `{
//      "deputes": [] }` — empty — as of this verification: nosdeputes.fr has
//      not yet ingested a roster for the 17th législature (in office since the
//      2024 dissolution). `/deputes/json` (all deputies, any legislature)
//      still returns the 16th législature's 618 rows, all with a `mandat_fin`
//      of 2024-06-09 or earlier, confirming the gap rather than a decode bug.
//      `currentMembers()` is unchanged — it is coded correctly for the
//      endpoint and will start returning rows the day nosdeputes.fr's roster
//      catches up.
//    • The dossiers/scrutins family of endpoints requires a législature number
//      in the path (undocumented for the flat `/dossiers/json` / `/votes/json`
//      forms the original scaffold guessed at, which 404 / redirect). `/17/…`
//      404s the same way for these too, so `currentLegislature` is pinned to
//      `"16"`, the last législature nosdeputes.fr has data for.
//    • `/16/scrutin/{numero}/json` (and the `/xml` and bare-HTML forms of the
//      same page) returned HTTP 500 for numero 1, 100, and 2000 — a live
//      server-side fault on nosdeputes.fr's end, not a shape mismatch. The
//      `votes` per-deputy-bucket shape in `ANScrutinDTO` remains the
//      unverified best guess from the original scaffold; the top-level fields
//      it shares with the (working) `/scrutins/json` list are now confirmed.
//      `voteDetail(numero:)` degrades to `ServiceError.decodeFailed` against
//      today's live site — re-verify the `votes` bucket shape once
//      nosdeputes.fr's detail endpoint is healthy again.
//
//  Every field stays optional and list decoding still tolerates an array, a
//  bare single object, a `null`, and the per-element envelope wrappers, so a
//  future schema surprise degrades to an empty page rather than a decode
//  failure.
//
//  Scaffolding for the "implement Politica for France" expansion. The members
//  + bill feed UI (`FranceMembersView` / `FranceBillsFeedView`) and the
//  world-map circonscription tap sheet (`member(forConstituency:)`) both
//  consume this service now.
//

import Foundation

/// Loads Assemblée nationale deputies, dossiers, and recorded votes from the
/// keyless `nosdeputes.fr` REST wrapper.
struct AssembleeNationaleService {
    var session: URLSession = NetworkingSession.shared

    private static let base = "https://www.nosdeputes.fr"

    /// The Assemblée législature the dossiers/scrutins endpoints are scoped to.
    /// nosdeputes.fr paths these `/{legislature}/…` and, as of the 2026-09-04
    /// live verification, has no data yet for the 17th législature (in office
    /// since the 2024 dissolution) — `/17/…` 404s the same way `/16/…` would
    /// for a législature that doesn't exist. `16` is the last législature the
    /// site has ingested; bump this once nosdeputes.fr catches up.
    private static let currentLegislature = "16"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build a nosdeputes.fr API request."
            case .badResponse(let code):
                "The nosdeputes.fr API returned HTTP \(code)."
            case .decodeFailed:
                "The nosdeputes.fr API returned an unexpected response."
            }
        }
    }

    // MARK: - Members

    /// The currently-sitting Assemblée nationale deputies, sorted by surname.
    ///
    /// `/deputes/enmandat/json` is the sitting roster; rows without an id / name
    /// / group are dropped defensively.
    func currentMembers() async throws -> [FranceMember] {
        let payload = try await fetch(ANDeputesListResponse.self,
                                      url: URL(string: "\(Self.base)/deputes/enmandat/json"))
        let rows = payload.deputes?.elements.compactMap { $0.depute } ?? []
        let members = rows.compactMap { FranceMember(dto: $0) }

        return members.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Full detail for one deputy, identified by their `slug`.
    func memberDetail(slug: String) async throws -> FranceMember {
        let slug = slug.trimmingCharacters(in: .whitespaces)
        guard !slug.isEmpty else { throw ServiceError.badURL }

        let data = try await fetchData(url: URL(string: "\(Self.base)/\(slug)/json"))
        guard let member = AssembleeNationaleService.decodeMemberDetail(data) else {
            throw ServiceError.decodeFailed
        }
        return member
    }

    /// The sitting député for a circonscription, identified by the bundled
    /// boundary's display name (e.g. "Ain – 4ème circonscription" —
    /// `FranceConstituencyBoundary.name`). nosdeputes.fr has no
    /// numeric-circonscription-code endpoint, so — like
    /// `CanadaParliamentService.member(forRiding:)` — this parses the
    /// département name and circonscription number out of both the boundary's
    /// label and each member's `constituency` string and compares those,
    /// rather than the raw text (which differ in punctuation and ordinal
    /// spelling: "4ème" on the map bundle vs. "4e" from the API).
    func member(forConstituency name: String) async throws -> FranceMember? {
        guard let target = Self.parseConstituencyLabel(name) else { return nil }
        return try await currentMembers().first {
            guard let candidate = $0.constituency.flatMap(Self.parseConstituencyLabel) else { return false }
            return candidate.number == target.number
                && Self.normalizedDepartment(candidate.department) == Self.normalizedDepartment(target.department)
        }
    }

    /// Pulls a `(département name, circonscription number)` pair out of a
    /// constituency label, regardless of whether it's shaped like the map
    /// bundle's "Ain – 4ème circonscription" or the API's "Ain (4e
    /// circonscription)" — both carry a leading département name followed by
    /// a number immediately before the word "circonscription". Returns `nil`
    /// for the one label with no such number (the single Saint-Pierre-et-
    /// Miquelon circonscription, named "Saint-Pierre-et-Miquelon –
    /// Saint-Pierre-et-Miquelon" in the bundle).
    static func parseConstituencyLabel(_ raw: String) -> (department: String, number: Int)? {
        guard let match = raw.range(of: #"(\d+)\S*\s*circonscription"#, options: .regularExpression) else {
            return nil
        }
        let numberDigits = raw[match].prefix { $0.isNumber }
        guard let number = Int(numberDigits) else { return nil }

        let department = raw[raw.startIndex..<match.lowerBound]
            .trimmingCharacters(in: CharacterSet(charactersIn: "–—-() ").union(.whitespaces))
        guard !department.isEmpty else { return nil }
        return (department, number)
    }

    /// Case- and diacritic-folds a département name for comparison, mirroring
    /// `CanadaParliamentService.normalizedRiding(_:)`.
    private static func normalizedDepartment(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }

    // MARK: - Bills (dossiers législatifs)

    /// The most-recent legislative dossiers
    /// (`/{legislature}/dossiers/date/json`), most-recent first, capped at
    /// `limit`.
    func recentBills(limit: Int = 40) async throws -> [FranceBill] {
        let take = max(limit, 1)
        let payload = try await fetch(ANDossiersListResponse.self,
                                      url: URL(string: "\(Self.base)/\(Self.currentLegislature)/dossiers/date/json"))
        let rows = payload.sections?.elements.compactMap { $0.section } ?? []
        let bills = rows.compactMap { FranceBill(dto: $0, legislature: Self.currentLegislature) }

        return Array(
            bills.sorted { ($0.lastUpdated ?? .distantPast) > ($1.lastUpdated ?? .distantPast) }
                .prefix(take)
        )
    }

    /// Full detail for one dossier, identified by its `id_dossier_institution`
    /// (falling back to its numeric `id` — nosdeputes.fr accepts either in the
    /// URL) via `/{legislature}/dossier/{slug}/json`.
    func billDetail(slug: String) async throws -> FranceBill {
        let slug = slug.trimmingCharacters(in: .whitespaces)
        guard !slug.isEmpty else { throw ServiceError.badURL }

        let data = try await fetchData(url: URL(string: "\(Self.base)/\(Self.currentLegislature)/dossier/\(slug)/json"))
        guard let bill = AssembleeNationaleService.decodeBillDetail(data, legislature: Self.currentLegislature) else {
            throw ServiceError.decodeFailed
        }
        return bill
    }

    // MARK: - Votes (scrutins publics)

    /// The most recent recorded votes (`/{legislature}/scrutins/json`),
    /// most-recent first, capped at `limit`. These are aggregate rows — no
    /// per-member breakdown (that comes from `voteDetail(numero:)`).
    func recentVotes(limit: Int = 40) async throws -> [FranceVote] {
        let take = max(limit, 1)
        let payload = try await fetch(ANVotesListResponse.self,
                                      url: URL(string: "\(Self.base)/\(Self.currentLegislature)/scrutins/json"))
        let rows = payload.scrutins?.elements.compactMap { $0.scrutin } ?? []
        let votes = rows.compactMap { FranceVote(aggregateDTO: $0) }

        return Array(
            votes.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
                .prefix(take)
        )
    }

    /// One recorded vote's per-deputy roll, identified by its `numero`, via
    /// `/{legislature}/scrutin/{numero}/json`. The tallies are recomputed from
    /// the roll when it decodes; otherwise the aggregate counts the endpoint
    /// reports are kept.
    func voteDetail(numero: String) async throws -> FranceVote {
        let numero = numero.trimmingCharacters(in: .whitespaces)
        guard !numero.isEmpty else { throw ServiceError.badURL }

        let data = try await fetchData(url: URL(string: "\(Self.base)/\(Self.currentLegislature)/scrutin/\(numero)/json"))
        guard let vote = AssembleeNationaleService.decodeVoteDetail(data, numero: numero) else {
            throw ServiceError.decodeFailed
        }
        return vote
    }

    // MARK: - Request plumbing

    /// Performs a GET and decodes the JSON body, mirroring
    /// `StortingService.fetch(_:url:)`.
    private func fetch<T: Decodable>(_ type: T.Type, url: URL?) async throws -> T {
        let data = try await fetchData(url: url)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ServiceError.decodeFailed
        }
    }

    /// Performs a GET and returns the raw body.
    private func fetchData(url: URL?) async throws -> Data {
        guard let url else { throw ServiceError.badURL }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }
        return data
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `StortingService` / `RiksdagService`: the DTOs stay file-private, but
// the decode + mapping path each endpoint runs is reachable from
// `AssembleeNationaleServiceTests` without a live network fixture. Malformed
// input yields an empty array / `nil` rather than throwing.

extension AssembleeNationaleService {
    /// Decodes a `/deputes/enmandat/json` response into roster rows.
    static func decodeMembers(_ data: Data) -> [FranceMember] {
        guard let payload = try? JSONDecoder().decode(ANDeputesListResponse.self, from: data) else { return [] }
        return (payload.deputes?.elements.compactMap { $0.depute } ?? []).compactMap { FranceMember(dto: $0) }
    }

    /// Decodes a `/{slug}/json` response into one deputy. The endpoint wraps the
    /// row under a `depute` key; a bare top-level object is tolerated too.
    static func decodeMemberDetail(_ data: Data) -> FranceMember? {
        guard let payload = try? JSONDecoder().decode(ANDeputeDetailResponse.self, from: data) else { return nil }
        guard let row = payload.depute ?? payload.inlineDepute else { return nil }
        return FranceMember(dto: row)
    }

    /// Decodes a `/{legislature}/dossiers/date/json` response into feed rows
    /// (without the sort + `prefix` `recentBills(...)` then applies).
    static func decodeBills(_ data: Data, legislature: String = AssembleeNationaleService.currentLegislature) -> [FranceBill] {
        guard let payload = try? JSONDecoder().decode(ANDossiersListResponse.self, from: data) else { return [] }
        return (payload.sections?.elements.compactMap { $0.section } ?? [])
            .compactMap { FranceBill(dto: $0, legislature: legislature) }
    }

    /// Decodes a `/{legislature}/dossier/{slug}/json` detail response into one
    /// dossier.
    static func decodeBillDetail(_ data: Data, legislature: String = AssembleeNationaleService.currentLegislature) -> FranceBill? {
        guard let payload = try? JSONDecoder().decode(ANDossierDetailResponse.self, from: data) else { return nil }
        guard let row = payload.section ?? payload.inlineSection else { return nil }
        return FranceBill(dto: row, legislature: legislature)
    }

    /// Decodes a `/{legislature}/scrutins/json` response into aggregate vote
    /// rows.
    static func decodeVotes(_ data: Data) -> [FranceVote] {
        guard let payload = try? JSONDecoder().decode(ANVotesListResponse.self, from: data) else { return [] }
        return (payload.scrutins?.elements.compactMap { $0.scrutin } ?? []).compactMap { FranceVote(aggregateDTO: $0) }
    }

    /// Decodes a `/{legislature}/scrutin/{numero}/json` response into a single
    /// vote with its per-deputy roll (when the `votes` buckets decode) or its
    /// aggregate counts.
    static func decodeVoteDetail(_ data: Data, numero: String) -> FranceVote? {
        guard let payload = try? JSONDecoder().decode(ANScrutinDetailResponse.self, from: data) else { return nil }
        guard let row = payload.scrutin ?? payload.inlineScrutin else { return nil }
        return FranceVote(detailDTO: row, fallbackNumero: numero)
    }
}

// MARK: - Date parsing

/// `nosdeputes.fr` dates come mostly as bare `yyyy-MM-dd`, occasionally with a
/// time component or in `dd/MM/yyyy` form. This tries each and returns `nil`
/// rather than throwing so one odd row can't fail a page.
enum ANDate {
    private static func fixed(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Paris")
        f.dateFormat = format
        return f
    }

    private static let day = fixed("yyyy-MM-dd")
    private static let dayTimeT = fixed("yyyy-MM-dd'T'HH:mm:ss")
    private static let dayTimeSpace = fixed("yyyy-MM-dd HH:mm:ss")
    private static let frenchDay = fixed("dd/MM/yyyy")
    private static let iso = ISO8601DateFormatter()

    static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }

        if raw.count == 10, raw.contains("-"), let d = day.date(from: raw) { return d }
        if raw.count == 10, raw.contains("/"), let d = frenchDay.date(from: raw) { return d }
        if let d = dayTimeT.date(from: raw) { return d }
        if let d = dayTimeSpace.date(from: raw) { return d }
        if let d = iso.date(from: raw) { return d }
        // A longer string with a leading ISO day.
        if raw.count > 10 { return day.date(from: String(raw.prefix(10))) }
        return nil
    }
}

// MARK: - Wire format
//
// All DTOs are `AN`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. Every field is optional
// so a schema addition can't break decoding.

/// A `nosdeputes.fr` list value normally arrives as a JSON array, but this
/// decodes a bare single object or a missing/`null` value into an array too, so
/// a one-row page can't fail decoding before the live-verification subtask.
private struct ANFlexibleList<Element: Decodable>: Decodable {
    let elements: [Element]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            elements = []
        } else if let many = try? container.decode([Element].self) {
            elements = many
        } else if let one = try? container.decode(Element.self) {
            elements = [one]
        } else {
            elements = []
        }
    }
}

/// A value that arrives as either a JSON number or a quoted string.
/// `nosdeputes.fr` mixes the two for ids and counts across endpoints.
private struct ANLooseValue: Decodable {
    let string: String

    var int: Int? { Int(string) }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            string = String(int)
        } else if let s = try? container.decode(String.self) {
            string = s
        } else if let double = try? container.decode(Double.self) {
            string = String(Int(double))
        } else {
            string = ""
        }
    }
}

/// The nested `groupe` object on a `/{slug}/json` member-detail response —
/// `{ organisme, fonction, debut_fonction }`, not `{ nom, acronyme }` as the
/// unverified scaffold assumed. `organisme` is the group's full name (e.g.
/// "Les Républicains"); the list endpoint carries no equivalent, only the flat
/// `groupe_sigle`.
private struct ANGroupeDTO: Decodable {
    let organisme: String?
}

// MARK: deputes

private struct ANDeputesListResponse: Decodable {
    let deputes: ANFlexibleList<ANDeputeEnvelope>?
}

/// Each `/deputes/enmandat/json` array element wraps the row under a `depute`
/// key. A bare row (no wrapper) is tolerated for the detail endpoint's inline
/// shape.
private struct ANDeputeEnvelope: Decodable {
    let depute: ANDeputeDTO?

    init(from decoder: Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: CodingKeys.self),
           let wrapped = try? keyed.decodeIfPresent(ANDeputeDTO.self, forKey: .depute) {
            depute = wrapped
        } else {
            depute = try? ANDeputeDTO(from: decoder)
        }
    }

    enum CodingKeys: String, CodingKey {
        case depute
    }
}

private struct ANDeputeDetailResponse: Decodable {
    let depute: ANDeputeDTO?
    let inlineDepute: ANDeputeDTO?

    init(from decoder: Decoder) throws {
        let keyed = try decoder.container(keyedBy: CodingKeys.self)
        depute = try keyed.decodeIfPresent(ANDeputeDTO.self, forKey: .depute)
        inlineDepute = try? ANDeputeDTO(from: decoder)
    }

    enum CodingKeys: String, CodingKey {
        case depute
    }
}

private struct ANDeputeDTO: Decodable {
    let id: ANLooseValue?
    let slug: String?
    let nom: String?
    let nomDeFamille: String?
    let prenom: String?
    let sexe: String?
    let dateNaissance: String?
    let numDeptmt: String?
    let nomCirco: String?
    let numCirco: ANLooseValue?
    let groupeSigle: String?
    let partiRattFinancier: String?
    let profession: String?
    let groupe: ANGroupeDTO?

    enum CodingKeys: String, CodingKey {
        case id
        case slug
        case nom
        case nomDeFamille = "nom_de_famille"
        case prenom
        case sexe
        case dateNaissance = "date_naissance"
        case numDeptmt = "num_deptmt"
        case nomCirco = "nom_circo"
        case numCirco = "num_circo"
        case groupeSigle = "groupe_sigle"
        case partiRattFinancier = "parti_ratt_financier"
        case profession
        case groupe
    }
}

// MARK: dossiers
//
// A dossier arrives under a `section` key (list envelope `sections`), not
// `dossier`/`dossiers` as the unverified scaffold assumed, and carries no
// document-type / status / summary fields — nosdeputes.fr models a dossier as
// a bundle of `seances` (sittings), not a bill's legislative stage.

private struct ANDossiersListResponse: Decodable {
    let sections: ANFlexibleList<ANSectionEnvelope>?
}

private struct ANSectionEnvelope: Decodable {
    let section: ANDossierDTO?

    init(from decoder: Decoder) throws {
        let keyed = try? decoder.container(keyedBy: CodingKeys.self)
        if let wrapped = try? keyed?.decodeIfPresent(ANDossierDTO.self, forKey: .section) {
            section = wrapped
        } else {
            section = try? ANDossierDTO(from: decoder)
        }
    }

    enum CodingKeys: String, CodingKey {
        case section
    }
}

private struct ANDossierDetailResponse: Decodable {
    let section: ANDossierDTO?
    let inlineSection: ANDossierDTO?

    init(from decoder: Decoder) throws {
        let keyed = try decoder.container(keyedBy: CodingKeys.self)
        section = try keyed.decodeIfPresent(ANDossierDTO.self, forKey: .section)
        inlineSection = try? ANDossierDTO(from: decoder)
    }

    enum CodingKeys: String, CodingKey {
        case section
    }
}

private struct ANDossierDTO: Decodable {
    let id: ANLooseValue?
    /// A readable identifier tied to the Assemblée's own site (`id_dossier_institution`),
    /// e.g. "accompagnement_malades_fin_vie" — present when nosdeputes.fr has
    /// attached an official dossier to this section, absent otherwise.
    let idDossierInstitution: String?
    let titre: String?
    let minDate: String?
    let maxDate: String?
    let urlInstitution: String?

    enum CodingKeys: String, CodingKey {
        case id
        case idDossierInstitution = "id_dossier_institution"
        case titre
        case minDate = "min_date"
        case maxDate = "max_date"
        case urlInstitution = "url_institution"
    }
}

// MARK: votes / scrutin
//
// A scrutin arrives under a `scrutin` key (list envelope `scrutins`), not
// `vote`/`votes`. `demandeurs` is an array of `{ demandeur }` rows (a scrutin
// can be requested by more than one group), and there is no aggregate
// non-voter count.

private struct ANVotesListResponse: Decodable {
    let scrutins: ANFlexibleList<ANVoteEnvelope>?
}

private struct ANVoteEnvelope: Decodable {
    let scrutin: ANVoteDTO?

    init(from decoder: Decoder) throws {
        let keyed = try? decoder.container(keyedBy: CodingKeys.self)
        if let wrapped = try? keyed?.decodeIfPresent(ANVoteDTO.self, forKey: .scrutin) {
            scrutin = wrapped
        } else {
            scrutin = try? ANVoteDTO(from: decoder)
        }
    }

    enum CodingKeys: String, CodingKey {
        case scrutin
    }
}

private struct ANDemandeurDTO: Decodable {
    let demandeur: String?
}

private struct ANVoteDTO: Decodable {
    let numero: ANLooseValue?
    let date: String?
    let titre: String?
    let sort: String?
    let type: String?
    let demandeurs: [ANDemandeurDTO]?
    let nombrePours: ANLooseValue?
    let nombreContres: ANLooseValue?
    let nombreAbstentions: ANLooseValue?

    enum CodingKeys: String, CodingKey {
        case numero
        case date
        case titre
        case sort
        case type
        case demandeurs
        case nombrePours = "nombre_pours"
        case nombreContres = "nombre_contres"
        case nombreAbstentions = "nombre_abstentions"
    }
}

private struct ANScrutinDetailResponse: Decodable {
    let scrutin: ANScrutinDTO?
    let inlineScrutin: ANScrutinDTO?

    init(from decoder: Decoder) throws {
        let keyed = try decoder.container(keyedBy: CodingKeys.self)
        scrutin = try keyed.decodeIfPresent(ANScrutinDTO.self, forKey: .scrutin)
        inlineScrutin = try? ANScrutinDTO(from: decoder)
    }

    enum CodingKeys: String, CodingKey {
        case scrutin
    }
}

/// The top-level fields here match the confirmed `/{legislature}/scrutins/json`
/// list shape (`ANVoteDTO`'s fields, plus this `votes` per-deputy breakdown).
/// The `votes` bucket shape itself is the original scaffold's unverified best
/// guess — `/{legislature}/scrutin/{numero}/json` returned HTTP 500 for every
/// numero tried live, so it could not be reconciled. Re-verify once
/// nosdeputes.fr's detail endpoint is healthy again.
private struct ANScrutinDTO: Decodable {
    let numero: ANLooseValue?
    let date: String?
    let titre: String?
    let sort: String?
    let type: String?
    let demandeurs: [ANDemandeurDTO]?
    let votes: ANScrutinBucketsDTO?

    enum CodingKeys: String, CodingKey {
        case numero
        case date
        case titre
        case sort
        case type
        case demandeurs
        case votes
    }
}

private struct ANScrutinBucketsDTO: Decodable {
    let pour: ANScrutinBucketDTO?
    let contre: ANScrutinBucketDTO?
    let abstention: ANScrutinBucketDTO?
    let nonvotant: ANScrutinBucketDTO?

    enum CodingKeys: String, CodingKey {
        case pour
        case contre
        case abstention
        case nonvotant
    }
}

private struct ANScrutinBucketDTO: Decodable {
    let nombre: ANLooseValue?
    let deputes: ANFlexibleList<ANDeputeEnvelope>?
    let depute: ANFlexibleList<ANDeputeEnvelope>?

    var members: [ANDeputeDTO] {
        let list = (deputes?.elements ?? []) + (depute?.elements ?? [])
        return list.compactMap { $0.depute }
    }
}

// MARK: - Mapping

private extension FranceMember {
    /// - Returns: `nil` when the row is missing the id / name / group a roster
    ///   entry needs.
    init?(dto: ANDeputeDTO) {
        let personID = dto.id?.string.trimmedNonEmpty
        let slug = dto.slug?.trimmedNonEmpty
        guard let identifier = personID ?? slug else { return nil }

        let name = dto.nom?.trimmedNonEmpty
            ?? [dto.prenom?.trimmedNonEmpty, dto.nomDeFamille?.trimmedNonEmpty]
                .compactMap { $0 }
                .joined(separator: " ")
                .trimmedNonEmpty
        guard let name else { return nil }

        guard let party = dto.groupeSigle?.trimmedNonEmpty else {
            return nil
        }

        let birthYear: Int? = {
            guard let date = ANDate.parse(dto.dateNaissance) else { return nil }
            return Calendar(identifier: .gregorian).component(.year, from: date)
        }()

        let circoNumber = dto.numCirco?.int
        let constituency: String? = {
            guard let base = dto.nomCirco?.trimmedNonEmpty else {
                return circoNumber.map { "\($0)e circonscription" }
            }
            guard let n = circoNumber else { return base }
            return "\(base) (\(n)e circonscription)"
        }()

        self.init(
            name: name,
            party: party,
            partyName: dto.groupe?.organisme?.trimmedNonEmpty,
            financialParty: dto.partiRattFinancier?.trimmedNonEmpty,
            constituency: constituency,
            departmentCode: dto.numDeptmt?.trimmedNonEmpty,
            circonscriptionNumber: circoNumber,
            personID: identifier,
            slug: slug ?? identifier,
            birthYear: birthYear,
            gender: dto.sexe?.trimmedNonEmpty?.uppercased(),
            profession: dto.profession?.trimmedNonEmpty
        )
    }
}

private extension FranceBill {
    /// `nosdeputes.fr`'s `section` carries no document-type / status / summary
    /// fields, so those stay `nil` here — see the wire-format note on
    /// `ANDossierDTO`. `legislature` isn't in the payload either; it's the
    /// législature number the request itself was scoped to.
    init?(dto: ANDossierDTO, legislature: String) {
        guard let dossierID = (dto.idDossierInstitution ?? dto.id?.string)?.trimmedNonEmpty else { return nil }

        let title = (dto.titre?.trimmedNonEmpty ?? "Dossier \(dossierID)")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        self.init(
            dossierID: dossierID,
            title: title.isEmpty ? "Dossier \(dossierID)" : title,
            shortTitle: nil,
            summary: nil,
            documentType: nil,
            legislature: legislature.trimmedNonEmpty,
            status: nil,
            lastUpdated: ANDate.parse(dto.maxDate),
            officialURLString: dto.urlInstitution?.trimmedNonEmpty
        )
    }
}

private extension FranceVote {
    /// Builds an aggregate vote from a `/{legislature}/scrutins/json` row.
    /// `demandeurs` is a list (a scrutin can be requested by more than one
    /// group); the endpoint reports no aggregate non-voter count, so
    /// `nonVotingVotes` stays 0 here.
    init?(aggregateDTO dto: ANVoteDTO) {
        guard let numero = dto.numero?.string.trimmedNonEmpty else { return nil }
        let adopted = FranceVote.wasAdopted(dto.sort)
        let requestedBy = (dto.demandeurs ?? [])
            .compactMap { $0.demandeur?.trimmedNonEmpty }
            .joined(separator: ", ")
        self.init(
            voteID: numero,
            subject: dto.titre?.trimmedNonEmpty,
            resultText: dto.sort?.trimmedNonEmpty,
            voteType: dto.type?.trimmedNonEmpty,
            requestedBy: requestedBy.trimmedNonEmpty,
            date: ANDate.parse(dto.date),
            adopted: adopted,
            forVotes: max(dto.nombrePours?.int ?? 0, 0),
            againstVotes: max(dto.nombreContres?.int ?? 0, 0),
            abstainVotes: max(dto.nombreAbstentions?.int ?? 0, 0),
            nonVotingVotes: 0,
            memberVotes: []
        )
    }

    /// Builds one vote from a `/{legislature}/scrutin/{numero}/json` detail —
    /// the per-deputy roll when the `votes` buckets are present, else the
    /// aggregate counts the row still carries.
    init?(detailDTO dto: ANScrutinDTO, fallbackNumero: String) {
        let numero = (dto.numero?.string.trimmedNonEmpty) ?? fallbackNumero.trimmedNonEmpty
        guard let numero else { return nil }

        func roll(_ bucket: ANScrutinBucketDTO?, _ position: FranceVotePosition) -> [FranceMemberVote] {
            (bucket?.members ?? []).compactMap { rep in
                let name = rep.nom?.trimmedNonEmpty
                    ?? [rep.prenom?.trimmedNonEmpty, rep.nomDeFamille?.trimmedNonEmpty]
                        .compactMap { $0 }
                        .joined(separator: " ")
                        .trimmedNonEmpty
                let identifier = (rep.slug ?? rep.id?.string)?.trimmedNonEmpty
                guard let label = name ?? identifier else { return nil }
                return FranceMemberVote(
                    id: identifier ?? label,
                    name: label,
                    party: rep.groupeSigle?.trimmedNonEmpty,
                    constituency: rep.nomCirco?.trimmedNonEmpty,
                    position: position
                )
            }
        }

        let memberVotes = roll(dto.votes?.pour, .pour)
            + roll(dto.votes?.contre, .contre)
            + roll(dto.votes?.abstention, .abstention)
            + roll(dto.votes?.nonvotant, .nonvotant)

        let forVotes = memberVotes.isEmpty
            ? max(dto.votes?.pour?.nombre?.int ?? 0, 0)
            : memberVotes.filter { $0.position == .pour }.count
        let againstVotes = memberVotes.isEmpty
            ? max(dto.votes?.contre?.nombre?.int ?? 0, 0)
            : memberVotes.filter { $0.position == .contre }.count
        let abstainVotes = memberVotes.isEmpty
            ? max(dto.votes?.abstention?.nombre?.int ?? 0, 0)
            : memberVotes.filter { $0.position == .abstention }.count
        let nonVotingVotes = memberVotes.isEmpty
            ? max(dto.votes?.nonvotant?.nombre?.int ?? 0, 0)
            : memberVotes.filter { $0.position == .nonvotant }.count

        let adopted = FranceVote.wasAdopted(dto.sort) || forVotes > againstVotes
        let requestedBy = (dto.demandeurs ?? [])
            .compactMap { $0.demandeur?.trimmedNonEmpty }
            .joined(separator: ", ")

        self.init(
            voteID: numero,
            subject: dto.titre?.trimmedNonEmpty,
            resultText: dto.sort?.trimmedNonEmpty,
            voteType: dto.type?.trimmedNonEmpty,
            requestedBy: requestedBy.trimmedNonEmpty,
            date: ANDate.parse(dto.date),
            adopted: adopted,
            forVotes: forVotes,
            againstVotes: againstVotes,
            abstainVotes: abstainVotes,
            nonVotingVotes: nonVotingVotes,
            memberVotes: memberVotes
        )
    }

    /// Whether the API's `sort` wording ("adopté" / "rejeté" / …) reads as a
    /// pass.
    static func wasAdopted(_ sort: String?) -> Bool {
        guard let sort = sort?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        return sort.hasPrefix("adopt")
    }
}

// MARK: - Helpers

private extension String {
    /// The string trimmed of surrounding whitespace/newlines, or `nil` when that
    /// leaves it empty.
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
