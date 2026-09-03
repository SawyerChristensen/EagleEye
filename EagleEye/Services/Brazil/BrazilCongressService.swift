//
//  BrazilCongressService.swift
//  EagleEye
//
//  A thin client for the Câmara dos Deputados (the lower house of Brazil's
//  Congresso Nacional) via its official open-data API at
//  `dadosabertos.camara.leg.br/api/v2`, mirroring how `CongressService` consumes
//  Congress.gov and how `UKParliamentService` / `CanadaParliamentService` /
//  `OireachtasService` / `BundestagParliamentService` consume their national
//  sources. One clean, keyless JSON API (the "Dados Abertos" portal) covers
//  everything this first slice needs:
//
//    • /deputados         — sitting deputados, party sigla, state sigla, photo
//    • /deputados/{id}     — one deputy in full
//    • /proposicoes        — legislative proposals: type, number/year, ementa
//    • /proposicoes/{id}   — one proposal in full (status + detailed ementa)
//    • /votacoes           — recorded votes: id, date, body, description, result
//    • /votacoes/{id}      — one vote's metadata
//    • /votacoes/{id}/votos — one row per deputy (Sim / Não / Abstenção / …)
//
//  ---------------------------------------------------------------------------
//  Scope
//  ---------------------------------------------------------------------------
//  Câmara only for now. The 81-seat Senado Federal has its own separate API
//  (`legis.senado.leg.br/dadosabertos`, XML-first) and is deferred to a later
//  subtask — the same "one primary chamber first" call made for the Seanad
//  (`OireachtasService`) and the Bundesrat (`BundestagParliamentService`).
//
//  ---------------------------------------------------------------------------
//  Endpoint shapes
//  ---------------------------------------------------------------------------
//  The DTOs / mapping / `decode*` seams below were modelled from the published
//  Dados Abertos API documentation (the Swagger at
//  `dadosabertos.camara.leg.br/swagger/api.html`) and then live-verified against
//  real responses on 2026-09-03. Corrections made in that pass:
//
//    • `/deputados` is now queried WITHOUT an `idLegislatura` filter. The bare
//      endpoint returns exactly the 513 currently-sitting deputados with their
//      current party; adding `idLegislatura=57` instead returns every person who
//      held a 57th-legislature seat at any point — former members, mid-term
//      substitutes, and a duplicate row per party switch (e.g. Amapá came back
//      with 18 rows / 15 people). Each row still carries its own `idLegislatura`,
//      so `BrazilMember.legislatura` is unaffected. `members(forUF:)` gained the
//      same `camaraID` de-duplication `currentMembers` already had, defensively.
//    • `/votacoes` (list and `/{id}`) carry no `descricaoResultado` field — only
//      `descricao` prose plus the `aprovacao` 0/1 flag — so `BrazilVote.outcome`
//      maps to `nil` and `passed` derives from `approvalFlag` / the tally.
//    • `/votacoes/{id}/votos` rows use `tipoVoto` values "Sim" / "Não" /
//      "Abstenção" / "Obstrução" / "Artigo 17" (the tie-break vote is spelled
//      "Artigo 17", not "Art. 17" — see `BrazilVotePosition`).
//
//  `/proposicoes` + `/proposicoes/{id}` matched the modelled shape and needed no
//  change.
//
//  Scaffolding for the "implement Politica for Brazil" expansion (see
//  `docs/InternationalExpansion.md`); nothing wires these methods into the UI
//  yet.
//

import Foundation

/// Loads deputados, legislative proposals, and recorded votes from the Câmara
/// dos Deputados open-data API.
struct BrazilCongressService {
    var session: URLSession = NetworkingSession.shared

    /// The legislatura (four-year term) that began in February 2023.
    static let currentLegislatura = 57

    private static let base = "https://dadosabertos.camara.leg.br/api/v2"

    /// Proposal types treated as "bills" for the feed — projeto de lei, projeto
    /// de lei complementar, proposta de emenda à Constituição, medida provisória.
    private static let billTypes = "PL,PLP,PEC,MPV"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build a Câmara dos Deputados API request."
            case .badResponse(let code):
                "The Câmara dos Deputados API returned HTTP \(code)."
            case .decodeFailed:
                "The Câmara dos Deputados API returned an unexpected response."
            }
        }
    }

    // MARK: - Members

    /// The currently-sitting deputados, sorted by name.
    ///
    /// The bare `/deputados` endpoint (no `idLegislatura` filter) returns exactly
    /// the 513 deputados in office right now, each with its current party — which
    /// is what a "current roster" wants. Filtering by `idLegislatura` instead
    /// folds in former members, substitutes, and a duplicate row per mid-term
    /// party switch, so it is deliberately not sent; `legislatura` is kept only as
    /// the value stamped onto a row whose payload somehow omits its own.
    ///
    /// `/deputados` pages via a `links` array carrying a `rel: "next"` href; this
    /// follows `next` until it stops appearing, keeping the loop capped
    /// defensively (513 seats at 100 per page is a handful of requests).
    func currentMembers(legislatura: Int = BrazilCongressService.currentLegislatura) async throws -> [BrazilMember] {
        var components = URLComponents(string: "\(Self.base)/deputados")!
        components.queryItems = [
            URLQueryItem(name: "ordem", value: "ASC"),
            URLQueryItem(name: "ordenarPor", value: "nome"),
            URLQueryItem(name: "itens", value: "100"),
        ]

        var url = components.url
        var members: [BrazilMember] = []

        for _ in 0..<20 {
            let payload = try await fetch(CAMListResponse<CAMDeputadoDTO>.self, url: url)
            members += payload.dados.compactMap { BrazilMember(dto: $0, legislatura: legislatura) }

            guard let next = payload.nextLink, let nextURL = URL(string: next), nextURL != url else { break }
            url = nextURL
        }

        // De-duplicate on the Câmara id (a page overlap or a mid-term
        // substitution can repeat a row), then sort by name.
        var byID: [String: BrazilMember] = [:]
        for member in members where byID[member.camaraID] == nil {
            byID[member.camaraID] = member
        }
        return byID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// The currently-sitting deputados elected in a given federal unit (state /
    /// Distrito Federal), by its two-letter sigla, e.g. "SP". Brazil elects
    /// deputados statewide by proportional representation, so a state has many —
    /// this returns all of them, name-sorted. `/deputados` has a `siglaUf`
    /// filter, so this is a single filtered request rather than a roster scan.
    /// Like `currentMembers`, it omits `idLegislatura` (the bare endpoint is
    /// already the current roster) and de-duplicates on `camaraID`.
    func members(forUF sigla: String,
                 legislatura: Int = BrazilCongressService.currentLegislatura) async throws -> [BrazilMember] {
        let uf = sigla.trimmingCharacters(in: .whitespaces).uppercased()
        guard !uf.isEmpty else { return [] }

        var components = URLComponents(string: "\(Self.base)/deputados")!
        components.queryItems = [
            URLQueryItem(name: "siglaUf", value: uf),
            URLQueryItem(name: "ordem", value: "ASC"),
            URLQueryItem(name: "ordenarPor", value: "nome"),
            URLQueryItem(name: "itens", value: "100"),
        ]

        let payload = try await fetch(CAMListResponse<CAMDeputadoDTO>.self, url: components.url)
        let members = payload.dados.compactMap { BrazilMember(dto: $0, legislatura: legislatura) }

        var byID: [String: BrazilMember] = [:]
        for member in members where byID[member.camaraID] == nil {
            byID[member.camaraID] = member
        }
        return byID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - Bills (legislative proposals)

    /// The most recently presented legislative proposals of a "bill" type
    /// (`PL` / `PLP` / `PEC` / `MPV`), most-recent first.
    ///
    /// - Parameter limit: how many proposals to keep after sorting.
    func recentBills(limit: Int = 40,
                     year: Int = Calendar(identifier: .gregorian).component(.year, from: Date())) async throws -> [BrazilBill] {
        var components = URLComponents(string: "\(Self.base)/proposicoes")!
        components.queryItems = [
            URLQueryItem(name: "siglaTipo", value: Self.billTypes),
            URLQueryItem(name: "ano", value: String(year)),
            URLQueryItem(name: "ordem", value: "DESC"),
            URLQueryItem(name: "ordenarPor", value: "id"),
            URLQueryItem(name: "itens", value: String(max(limit, 50))),
        ]

        let payload = try await fetch(CAMListResponse<CAMProposicaoDTO>.self, url: components.url)
        let bills = payload.dados.compactMap { BrazilBill(dto: $0) }
        // The list endpoint has no status/date, so id order (≈ presentation
        // order) is the recency proxy; keep it and take the head.
        return Array(bills.prefix(limit))
    }

    /// Full detail for one proposal, identified by its Câmara integer id — adds
    /// the detailed ementa, the current procedural situation, and dates that the
    /// list endpoint omits.
    func billDetail(id: String) async throws -> BrazilBill {
        var components = URLComponents(string: "\(Self.base)/proposicoes/\(id)")!
        components.queryItems = []

        let payload = try await fetch(CAMItemResponse<CAMProposicaoDTO>.self, url: components.url)
        guard let bill = BrazilBill(dto: payload.dados) else { throw ServiceError.decodeFailed }
        return bill
    }

    // MARK: - Votes (votações)

    /// The most recent recorded votes, most-recent first. The list rows carry
    /// only metadata (no per-member breakdown) — call `voteDetail(id:)` to expand
    /// one, mirroring `recentBills` / `billDetail`.
    ///
    /// - Parameter limit: how many votes to keep after sorting.
    func recentVotes(limit: Int = 40) async throws -> [BrazilVote] {
        var components = URLComponents(string: "\(Self.base)/votacoes")!
        components.queryItems = [
            URLQueryItem(name: "ordem", value: "DESC"),
            URLQueryItem(name: "ordenarPor", value: "dataHoraRegistro"),
            URLQueryItem(name: "itens", value: String(max(limit, 50))),
        ]

        let payload = try await fetch(CAMListResponse<CAMVotacaoDTO>.self, url: components.url)
        let votes = payload.dados.compactMap { BrazilVote(dto: $0, memberVotes: []) }
        let sorted = votes.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        return Array(sorted.prefix(limit))
    }

    /// One recorded vote in full: its metadata plus the per-deputy Sim / Não /
    /// Abstenção / Obstrução breakdown from `/votacoes/{id}/votos`.
    func voteDetail(id: String) async throws -> BrazilVote {
        var metaComponents = URLComponents(string: "\(Self.base)/votacoes/\(id)")!
        metaComponents.queryItems = []
        let meta = try await fetch(CAMItemResponse<CAMVotacaoDTO>.self, url: metaComponents.url)

        var votosComponents = URLComponents(string: "\(Self.base)/votacoes/\(id)/votos")!
        votosComponents.queryItems = []
        let votos = try await fetch(CAMListResponse<CAMVotoDTO>.self, url: votosComponents.url)
        let memberVotes = votos.dados.compactMap { BrazilMemberVote(dto: $0) }

        guard let vote = BrazilVote(dto: meta.dados, memberVotes: memberVotes) else {
            throw ServiceError.decodeFailed
        }
        return vote
    }

    // MARK: - Request plumbing

    /// Performs a GET and decodes the JSON body, mirroring
    /// `OireachtasService.fetch(_:url:)` / `BundestagParliamentService.fetch(_:url:)`.
    private func fetch<T: Decodable>(_ type: T.Type, url: URL?) async throws -> T {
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

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ServiceError.decodeFailed
        }
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `OireachtasService` / `BundestagParliamentService`: the DTOs stay
// file-private, but the decode + mapping path each endpoint runs is reachable
// from `BrazilCongressServiceTests` without a live network fixture. Malformed
// input yields an empty array / `nil` rather than throwing, so one bad page
// can't crash a caller.

extension BrazilCongressService {
    /// Decodes a `/deputados` page into roster rows for the given legislatura,
    /// matching what `currentMembers(legislatura:)` maps each page through.
    static func decodeMembers(_ data: Data, legislatura: Int) -> [BrazilMember] {
        guard let payload = try? JSONDecoder().decode(CAMListResponse<CAMDeputadoDTO>.self, from: data) else { return [] }
        return payload.dados.compactMap { BrazilMember(dto: $0, legislatura: legislatura) }
    }

    /// Decodes a `/proposicoes` list page into feed rows (without the recency
    /// `prefix(limit)` `recentBills(limit:)` then applies).
    static func decodeBills(_ data: Data) -> [BrazilBill] {
        guard let payload = try? JSONDecoder().decode(CAMListResponse<CAMProposicaoDTO>.self, from: data) else { return [] }
        return payload.dados.compactMap { BrazilBill(dto: $0) }
    }

    /// Decodes a `/proposicoes/{id}` response into a single proposal.
    static func decodeBillDetail(_ data: Data) -> BrazilBill? {
        guard let payload = try? JSONDecoder().decode(CAMItemResponse<CAMProposicaoDTO>.self, from: data) else { return nil }
        return BrazilBill(dto: payload.dados)
    }

    /// Decodes a `/votacoes` list page into metadata-only feed rows.
    static func decodeVotes(_ data: Data) -> [BrazilVote] {
        guard let payload = try? JSONDecoder().decode(CAMListResponse<CAMVotacaoDTO>.self, from: data) else { return [] }
        return payload.dados.compactMap { BrazilVote(dto: $0, memberVotes: []) }
    }

    /// Decodes a `/votacoes/{id}/votos` response into the per-deputy breakdown.
    static func decodeVoteMembers(_ data: Data) -> [BrazilMemberVote] {
        guard let payload = try? JSONDecoder().decode(CAMListResponse<CAMVotoDTO>.self, from: data) else { return [] }
        return payload.dados.compactMap { BrazilMemberVote(dto: $0) }
    }
}

// MARK: - Date parsing

/// Câmara timestamps are Brasília-local with no offset — either a full
/// "yyyy-MM-dd'T'HH:mm" / "yyyy-MM-dd'T'HH:mm:ss" or a bare "yyyy-MM-dd". This
/// tries each and returns `nil` rather than throwing so one odd row can't fail a
/// page.
enum CamaraDate {
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Sao_Paulo")
        f.dateFormat = format
        return f
    }

    private static let day = formatter("yyyy-MM-dd")
    private static let minute = formatter("yyyy-MM-dd'T'HH:mm")
    private static let second = formatter("yyyy-MM-dd'T'HH:mm:ss")

    static func parse(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.count == 10 { return day.date(from: raw) }
        if let stamp = second.date(from: raw) { return stamp }
        if let stamp = minute.date(from: raw) { return stamp }
        return ISO8601DateFormatter().date(from: raw)
    }
}

// MARK: - Wire format
//
// All DTOs are `CAM`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. Every field is optional
// so a schema addition on the API's end can't break decoding. The Dados Abertos
// API wraps a list in `{ "dados": [ … ], "links": [ { "rel": "next", "href": … } ] }`
// and a single item in `{ "dados": { … }, "links": [ … ] }`.

private struct CAMLinkDTO: Decodable {
    let rel: String?
    let href: String?
}

private struct CAMListResponse<Element: Decodable>: Decodable {
    let dados: [Element]
    let links: [CAMLinkDTO]?

    /// The `href` of the `rel: "next"` link, when the list has a further page.
    var nextLink: String? {
        links?.first { $0.rel?.lowercased() == "next" }?.href
    }
}

private struct CAMItemResponse<Element: Decodable>: Decodable {
    let dados: Element
    let links: [CAMLinkDTO]?
}

// MARK: Deputados

private struct CAMDeputadoDTO: Decodable {
    let id: Int?
    let nome: String?
    let siglaPartido: String?
    let siglaUf: String?
    let idLegislatura: Int?
    let urlFoto: String?
    let email: String?
}

// MARK: Proposições

private struct CAMProposicaoDTO: Decodable {
    let id: Int?
    let siglaTipo: String?
    let numero: Int?
    let ano: Int?
    let ementa: String?
    let ementaDetalhada: String?
    let dataApresentacao: String?
    let statusProposicao: CAMStatusProposicaoDTO?
}

private struct CAMStatusProposicaoDTO: Decodable {
    let dataHora: String?
    let descricaoTramitacao: String?
    let descricaoSituacao: String?
}

// MARK: Votações

private struct CAMVotacaoDTO: Decodable {
    let id: String?
    let data: String?
    let dataHoraRegistro: String?
    let siglaOrgao: String?
    let descricao: String?
    // 0 / 1 approval flag. The API carries no separate result string on either
    // `/votacoes` or `/votacoes/{id}` — `descricao` is the only prose — so this
    // flag is what `BrazilVote.passed` reads.
    let aprovacao: Int?
}

private struct CAMVotoDTO: Decodable {
    let tipoVoto: String?
    let deputado_: CAMVotoDeputadoDTO?
}

private struct CAMVotoDeputadoDTO: Decodable {
    let id: Int?
    let nome: String?
    let siglaPartido: String?
    let siglaUf: String?
}

// MARK: - Mapping

private extension BrazilMember {
    /// - Parameter legislatura: the term the roster was fetched for (already the
    ///   `idLegislatura` filter of the request); recorded on the row when the
    ///   payload doesn't carry its own.
    /// - Returns: `nil` when the row is missing the fields a roster entry needs.
    init?(dto: CAMDeputadoDTO, legislatura: Int) {
        guard let id = dto.id else { return nil }
        let name = dto.nome?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name, !name.isEmpty else { return nil }

        self.init(
            name: name,
            party: dto.siglaPartido?.trimmingCharacters(in: .whitespaces).nonEmpty ?? "Sem partido",
            uf: dto.siglaUf?.trimmingCharacters(in: .whitespaces).uppercased() ?? "",
            legislatura: dto.idLegislatura ?? legislatura,
            camaraID: String(id),
            photoURL: dto.urlFoto.flatMap { URL(string: $0) },
            email: dto.email?.trimmingCharacters(in: .whitespaces).nonEmpty
        )
    }
}

private extension BrazilBill {
    init?(dto: CAMProposicaoDTO) {
        guard let id = dto.id else { return nil }
        let type = dto.siglaTipo?.trimmingCharacters(in: .whitespaces).nonEmpty ?? "PROP"

        let ementa = dto.ementa?
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Fall back to the designation so a row with a blank ementa still shows
        // something meaningful rather than being dropped.
        let summary = ementa?.nonEmpty
            ?? [type, dto.numero.map(String.init), dto.ano.map { "/\($0)" }].compactMap { $0 }.joined(separator: " ")

        self.init(
            camaraID: String(id),
            type: type,
            number: dto.numero,
            year: dto.ano,
            summary: summary,
            detailedSummary: dto.ementaDetalhada?
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty,
            situation: dto.statusProposicao?.descricaoSituacao?.trimmingCharacters(in: .whitespaces).nonEmpty,
            lastStep: dto.statusProposicao?.descricaoTramitacao?.trimmingCharacters(in: .whitespaces).nonEmpty,
            presentedOn: CamaraDate.parse(dto.dataApresentacao),
            lastUpdated: CamaraDate.parse(dto.statusProposicao?.dataHora) ?? CamaraDate.parse(dto.dataApresentacao)
        )
    }
}

private extension BrazilVote {
    /// - Parameter memberVotes: the per-deputy breakdown, already mapped — empty
    ///   for a row that came from the `/votacoes` list feed.
    init?(dto: CAMVotacaoDTO, memberVotes: [BrazilMemberVote]) {
        guard let id = dto.id?.trimmingCharacters(in: .whitespaces).nonEmpty else { return nil }

        let counts = Dictionary(grouping: memberVotes, by: \.position).mapValues(\.count)

        self.init(
            voteID: id,
            subject: dto.descricao?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "Votação",
            organ: dto.siglaOrgao?.trimmingCharacters(in: .whitespaces).nonEmpty,
            // The API has no dedicated result string; `passed` falls back to the
            // `aprovacao` flag below.
            outcome: nil,
            approvalFlag: dto.aprovacao,
            date: CamaraDate.parse(dto.dataHoraRegistro) ?? CamaraDate.parse(dto.data),
            yesCount: counts[.yes] ?? 0,
            noCount: counts[.no] ?? 0,
            abstainCount: counts[.abstain] ?? 0,
            otherCount: (counts[.obstruction] ?? 0) + (counts[.presiding] ?? 0),
            memberVotes: memberVotes
        )
    }
}

private extension BrazilMemberVote {
    init?(dto: CAMVotoDTO) {
        guard let position = BrazilVotePosition(apiValue: dto.tipoVoto) else { return nil }
        let name = dto.deputado_?.nome?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "Deputada/o"
        self.init(
            id: dto.deputado_?.id.map(String.init) ?? name,
            name: name,
            party: dto.deputado_?.siglaPartido?.trimmingCharacters(in: .whitespaces).nonEmpty,
            uf: dto.deputado_?.siglaUf?.trimmingCharacters(in: .whitespaces).uppercased().nonEmpty,
            position: position
        )
    }
}

// MARK: - Helpers

private extension String {
    /// `nil` when the string is empty, itself otherwise — trims the "" vs. nil
    /// bookkeeping the mappers above would otherwise repeat.
    var nonEmpty: String? { isEmpty ? nil : self }
}
