//
//  AustraliaParliamentService.swift
//  EagleEye
//
//  A thin client for Australian federal parliament data, mirroring how
//  `CongressService` consumes Congress.gov and how `UKParliamentService` /
//  `CanadaParliamentService` / `OireachtasService` consume their national
//  sources.
//
//  Australia has no single official parliament API, so — as flagged in
//  `docs/InternationalExpansion.md` (candidate #4, "data is more bulk/scrape
//  than clean API") — this pulls members + divisions from the one documented
//  machine-readable interface that fits:
//
//    • Members + divisions (votes) — the TheyVoteForYou API
//      (`theyvoteforyou.org.au/api/v1`), the mySociety-lineage project that is
//      the Australian analogue of TheyWorkForYou. JSON, but it requires a free
//      API key (register at https://theyvoteforyou.org.au/help/data). Handled
//      the same way `LegiScanService` handles its key: without one, the member
//      and division calls throw `.missingAPIKey` and the eventual UI shows an
//      empty state rather than crashing.
//
//  ---------------------------------------------------------------------------
//  Bills: no keyless source available
//  ---------------------------------------------------------------------------
//  The Federal Register of Legislation API (`api.prod.legislation.gov.au/v1`)
//  was the original target, but a live probe of its OData `$metadata`
//  (2026-09) confirmed its `Collection` enum has NO `Bill` member — it carries
//  only enacted law (`Act`) and instruments (`LegislativeInstrument`,
//  `NotifiableInstrument`, …), never bills-in-progress. No other keyless
//  federal bills feed exists: the APH "Bills before Parliament" pages sit
//  behind a WAF with no API, `data.gov.au` has no federal bills dataset, and
//  the OpenAustralia API is Hansard-only and keyed. So `recentBills` /
//  `billDetail` throw `.billsSourceUnavailable`, and `AustraliaBillsFeedView`
//  shows its "Error collecting bill information" state honestly until a viable
//  source turns up (see the standing-task subtask).
//
//  ---------------------------------------------------------------------------
//  Setting up your own TheyVoteForYou API key
//  ---------------------------------------------------------------------------
//    1. Register a free account and request a key at
//       https://theyvoteforyou.org.au/help/data.
//    2. In the EagleEye/EagleEye folder, add a `TheyVoteForYouAPIKey` entry to
//       `Secrets.plist` (copy `Secrets.example.plist` first if you haven't),
//       or set the `THEYVOTEFORYOU_API_KEY` environment variable in your
//       scheme, or add a `TheyVoteForYouAPIKey` entry to Info.plist. See
//       `configuredAPIKey` below for the resolution order.
//
//  NOTE: the TheyVoteForYou DTOs below were reconciled (2026-09) against that
//  project's open-source jbuilder view templates and API docs on GitHub
//  (`openaustralia/theyvoteforyou`, `app/views/api/v1/**`,
//  `app/controllers/api/v1/**`) — the `/people`, `/divisions`, and
//  `/divisions/{id}` response shapes here match those templates exactly,
//  including the snake_case keys (`latest_member`, `aye_votes`, `first_name`,
//  …) that `fetch` now maps via `.convertFromSnakeCase`. They still have NOT
//  been checked against a real HTTP response: the live API sits behind a
//  Cloudflare bot-challenge from CI and needs a key, so a real-response pass
//  still needs a human with a key.
//
//  Scaffolding for the "implement Politica for Australia" expansion; nothing
//  wires these methods into the UI yet.
//

import Foundation

/// Loads members, bills, and divisions for the Parliament of Australia.
struct AustraliaParliamentService {
    /// Placeholder used when no real TheyVoteForYou key has been configured.
    static let apiKeyPlaceholder = "YOUR_THEYVOTEFORYOU_API_KEY"

    var apiKey: String = AustraliaParliamentService.configuredAPIKey
    var session: URLSession = NetworkingSession.shared

    private static let tvfyBase = "https://theyvoteforyou.org.au/api/v1"

    enum ServiceError: LocalizedError, LegislatureLoadDiagnosable {
        case missingAPIKey
        case billsSourceUnavailable
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "No TheyVoteForYou API key configured."
            case .billsSourceUnavailable:
                "No machine-readable source for Australian federal bills is available."
            case .badURL:
                "Could not build an Australian parliament API request."
            case .badResponse(let code):
                "The Australian parliament API returned HTTP \(code)."
            case .decodeFailed:
                "The Australian parliament API returned an unexpected response."
            }
        }

        /// `LegislatureLoadDiagnosable` — lets `LegislatureListStore` tell a
        /// keyless build apart from the permanent absence of any bills source,
        /// so each empty state can be worded for its own case.
        var isMissingAPIKey: Bool {
            if case .missingAPIKey = self { true } else { false }
        }

        var isSourcePermanentlyUnavailable: Bool {
            if case .billsSourceUnavailable = self { true } else { false }
        }
    }

    // MARK: - Members

    /// The current sitting members of the given chamber, sorted by surname.
    ///
    /// TheyVoteForYou's `/people` endpoint returns every person in the dataset;
    /// this keeps those with a current membership in the requested chamber.
    ///
    /// - Parameter chamber: `.house` for MPs, `.senate` for Senators.
    func currentMembers(chamber: AustraliaChamber = .house) async throws -> [AustraliaMember] {
        try requireKey()

        var components = URLComponents(string: "\(Self.tvfyBase)/people.json")!
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)]

        let people = try await fetch([AUSPersonDTO].self, url: components.url)
        return people
            .compactMap { AustraliaMember(dto: $0, chamber: chamber) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The sitting MP for a named electorate, or `nil` if the name doesn't
    /// resolve to a current House seat. The people endpoint has no
    /// per-electorate filter, so this scans the full roster; names are compared
    /// with dashes and diacritics normalized away, since a boundary dataset and
    /// the roster may punctuate them differently (mirrors `OireachtasService`).
    func member(forElectorate name: String) async throws -> AustraliaMember? {
        let target = Self.normalizedName(name)
        return try await currentMembers(chamber: .house).first {
            guard let electorate = $0.electorate else { return false }
            return Self.normalizedName(electorate) == target
        }
    }

    // MARK: - Bills

    /// Always throws `.billsSourceUnavailable`: Australia publishes no
    /// keyless machine-readable feed of federal bills-in-progress (see the file
    /// header). Kept so `AustraliaBillsFeedView` has a call to make and shows
    /// its error state; swap the body when a viable source turns up.
    ///
    /// - Parameter limit: unused; retained so the eventual real implementation
    ///   keeps the same signature.
    func recentBills(limit: Int = 40) async throws -> [AustraliaBill] {
        throw ServiceError.billsSourceUnavailable
    }

    /// Always throws `.billsSourceUnavailable`, for the same reason as
    /// `recentBills(limit:)`.
    func billDetail(registerID: String) async throws -> AustraliaBill {
        throw ServiceError.billsSourceUnavailable
    }

    // MARK: - Divisions (roll-call votes)

    /// The most recent recorded divisions in the given chamber, most-recent
    /// first. TheyVoteForYou's list rows carry only the tally; call
    /// `divisionDetail(id:)` for the per-member breakdown.
    ///
    /// - Parameter limit: how many divisions to keep after sorting.
    func recentDivisions(chamber: AustraliaChamber = .house, limit: Int = 40) async throws -> [AustraliaDivision] {
        try requireKey()

        var components = URLComponents(string: "\(Self.tvfyBase)/divisions.json")!
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "house", value: chamber.apiCode),
        ]

        let rows = try await fetch([AUSDivisionSummaryDTO].self, url: components.url)
        let divisions = rows.map { AustraliaDivision(summary: $0, chamber: chamber) }
        let sorted = divisions.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        return Array(sorted.prefix(limit))
    }

    /// Full detail for one division, including the per-member Aye/No breakdown.
    func divisionDetail(id: Int) async throws -> AustraliaDivision {
        try requireKey()

        var components = URLComponents(string: "\(Self.tvfyBase)/divisions/\(id).json")!
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)]

        let dto = try await fetch(AUSDivisionDetailDTO.self, url: components.url)
        return AustraliaDivision(detail: dto)
    }

    // MARK: - Request plumbing

    private func requireKey() throws {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }
    }

    /// Lowercases, strips diacritics, and flattens every dash / apostrophe / dot
    /// to a single space so "O'Connor" and "O Connor" compare equal (mirrors
    /// `OireachtasService.normalizedName`).
    private static func normalizedName(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let spaced = folded.replacingOccurrences(
            of: "[\\-\\u2010-\\u2015]+", with: " ", options: .regularExpression
        )
        return spaced.split(whereSeparator: { $0 == " " || $0 == "'" || $0 == "." })
            .joined(separator: " ")
    }

    /// A decoder configured for TheyVoteForYou's snake_case JSON keys
    /// (`latest_member`, `aye_votes`, `first_name`, …).
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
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
            return try Self.makeDecoder().decode(T.self, from: data)
        } catch {
            throw ServiceError.decodeFailed
        }
    }

    // MARK: - API key resolution

    /// Resolves the API key the same way `LegiScanService.configuredAPIKey`
    /// does: an env var, then a key pool drawn from `Secrets.plist` (or
    /// Info.plist), randomly assigned per install. Falls back to the
    /// placeholder, which keeps the member / division calls throwing
    /// `.missingAPIKey` rather than hitting the API unauthenticated.
    static var configuredAPIKey: String {
        if let env = ProcessInfo.processInfo.environment["THEYVOTEFORYOU_API_KEY"], !env.isEmpty {
            return env
        }
        let pool = APIKeyPool.keys(forKey: "TheyVoteForYouAPIKey", placeholder: apiKeyPlaceholder)
        if let key = APIKeyPool.assignedKey(from: pool, persistenceKey: "apiKeyPool.theyvoteforyou") {
            return key
        }
        return apiKeyPlaceholder
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `OireachtasService` / `UKParliamentService`: the DTOs stay
// file-private, but the decode + mapping path each source runs is reachable
// from a test without a live network fixture. Malformed input yields an empty
// array / `nil` rather than throwing. (No bills seams — there is no bills
// source; see the file header.)

extension AustraliaParliamentService {
    /// Decodes a TheyVoteForYou `/people` payload into roster rows for the
    /// given chamber, matching what `currentMembers(chamber:)` maps through.
    static func decodeMembers(_ data: Data, chamber: AustraliaChamber) -> [AustraliaMember] {
        guard let people = try? makeDecoder().decode([AUSPersonDTO].self, from: data) else { return [] }
        return people.compactMap { AustraliaMember(dto: $0, chamber: chamber) }
    }

    /// Decodes a TheyVoteForYou `/divisions` list page into tally-only rows.
    static func decodeDivisions(_ data: Data, chamber: AustraliaChamber) -> [AustraliaDivision] {
        guard let rows = try? makeDecoder().decode([AUSDivisionSummaryDTO].self, from: data) else { return [] }
        return rows.map { AustraliaDivision(summary: $0, chamber: chamber) }
    }

    /// Decodes a TheyVoteForYou `/divisions/{id}` response into a division with
    /// its per-member Aye/No breakdown.
    static func decodeDivisionDetail(_ data: Data) -> AustraliaDivision? {
        guard let dto = try? makeDecoder().decode(AUSDivisionDetailDTO.self, from: data) else { return nil }
        return AustraliaDivision(detail: dto)
    }
}

// MARK: - Date parsing

/// TheyVoteForYou division dates are bare `yyyy-MM-dd`; some rows carry a full
/// ISO-8601 timestamp instead. This tries both and returns `nil` rather than
/// throwing so one odd row can't fail a page.
enum AustraliaParliamentDate {
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Australia/Canberra")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parse(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.count == 10, let day = dayFormatter.date(from: raw) { return day }
        if let stamp = isoFormatter.date(from: raw) { return stamp }
        return ISO8601DateFormatter().date(from: raw)
    }
}

// MARK: - Wire format
//
// All DTOs are `AUS`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. Every field is optional
// so a schema addition on a provider's end can't break decoding.

// MARK: TheyVoteForYou — people
//
// `GET /api/v1/people.json` → an array of the `people/_person.json.jbuilder`
// partial: `{ id, latest_member: { id, name: { first, last }, electorate,
// house, party } }`. There is no `latest_member_name` and no `state` field —
// the roster carries only the five keys above.

private struct AUSPersonDTO: Decodable {
    let id: Int?
    let latestMember: AUSMembershipDTO?
}

private struct AUSMembershipDTO: Decodable {
    let id: Int?
    let name: AUSNameDTO?
    let electorate: String?
    let house: String?
    let party: String?
}

private struct AUSNameDTO: Decodable {
    let first: String?
    let last: String?
}

// MARK: TheyVoteForYou — divisions
//
// `GET /api/v1/divisions.json` → an array of the
// `divisions/_division.json.jbuilder` partial. `GET /api/v1/divisions/{id}.json`
// → that same partial plus `summary` (Hansard/markdown motion text — not an
// outcome verdict, so it isn't mapped onto `AustraliaDivision.outcome`) and a
// `votes` array of `votes/_vote.json.jbuilder`:
// `{ vote, member: { id, person: { id }, first_name, last_name, electorate,
// party } }`.

private struct AUSDivisionSummaryDTO: Decodable {
    let id: Int?
    let name: String?
    let date: String?
    let house: String?
    let number: Int?
    let ayeVotes: Int?
    let noVotes: Int?
    let possibleTurnout: Int?
}

private struct AUSDivisionDetailDTO: Decodable {
    let id: Int?
    let name: String?
    let date: String?
    let house: String?
    let number: Int?
    let ayeVotes: Int?
    let noVotes: Int?
    let votes: [AUSMemberVoteDTO]?
}

private struct AUSMemberVoteDTO: Decodable {
    let vote: String?
    let member: AUSVoteMemberDTO?
}

private struct AUSVoteMemberDTO: Decodable {
    /// The per-term membership id. `person.id` is the stable person id, which is
    /// what `AustraliaMember.personID` is keyed on, so prefer it.
    let id: Int?
    let person: AUSPersonRefDTO?
    let firstName: String?
    let lastName: String?
    let electorate: String?
    let party: String?
}

private struct AUSPersonRefDTO: Decodable {
    let id: Int?
}

// MARK: - Mapping

private extension AustraliaMember {
    /// - Returns: `nil` when the person has no current membership in `chamber`
    ///   or is missing the fields a roster row needs.
    init?(dto: AUSPersonDTO, chamber: AustraliaChamber) {
        guard let personID = dto.id, let membership = dto.latestMember else { return nil }
        guard AustraliaChamber(code: membership.house) == chamber else { return nil }

        let name = [membership.name?.first, membership.name?.last]
            .compactMap { $0?.isEmpty == false ? $0 : nil }
            .joined(separator: " ")
        guard !name.isEmpty else { return nil }

        self.init(
            name: name,
            party: membership.party.flatMap { $0.isEmpty ? nil : $0 } ?? "Independent",
            chamber: chamber,
            electorate: (chamber == .house) ? membership.electorate.flatMap { $0.isEmpty ? nil : $0 } : nil,
            // The `/people` roster carries no state/territory field; a member's
            // state stays `nil` from this source.
            state: nil,
            personID: personID
        )
    }
}

private extension AustraliaDivision {
    init(summary dto: AUSDivisionSummaryDTO, chamber: AustraliaChamber) {
        self.init(
            divisionID: dto.id ?? 0,
            chamber: AustraliaChamber(code: dto.house) == chamber ? chamber : AustraliaChamber(code: dto.house),
            name: dto.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Division",
            outcome: nil,
            date: AustraliaParliamentDate.parse(dto.date),
            ayeCount: dto.ayeVotes ?? 0,
            noCount: dto.noVotes ?? 0,
            memberVotes: []
        )
    }

    init(detail dto: AUSDivisionDetailDTO) {
        let votes: [AustraliaMemberVote] = (dto.votes ?? []).compactMap { row in
            guard let member = row.member else { return nil }
            guard let id = member.person?.id ?? member.id else { return nil }
            // TheyVoteForYou vote strings: "aye" / "no" plus teller variants
            // ("tellaye" / "tellno"). Map the tellers with their side; anything
            // else (e.g. "both", an abstention) counts as "no".
            let raw = row.vote?.lowercased() ?? ""
            let position: AustraliaVotePosition = (raw == "aye" || raw == "tellaye") ? .aye : .no
            let name = [member.firstName, member.lastName]
                .compactMap { $0?.isEmpty == false ? $0 : nil }
                .joined(separator: " ")
            return AustraliaMemberVote(
                id: id,
                name: name.isEmpty ? "Member" : name,
                position: position
            )
        }

        self.init(
            divisionID: dto.id ?? 0,
            chamber: AustraliaChamber(code: dto.house),
            name: dto.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Division",
            // TheyVoteForYou publishes no outcome-verdict field, so `passed`
            // derives from the tally instead.
            outcome: nil,
            date: AustraliaParliamentDate.parse(dto.date),
            ayeCount: dto.ayeVotes ?? votes.filter { $0.position == .aye }.count,
            noCount: dto.noVotes ?? votes.filter { $0.position == .no }.count,
            memberVotes: votes
        )
    }
}
