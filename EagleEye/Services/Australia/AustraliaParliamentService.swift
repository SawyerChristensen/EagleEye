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
//  than clean API") — this pulls from the two best documented machine-readable
//  interfaces:
//
//    • Members + divisions (votes) — the TheyVoteForYou API
//      (`theyvoteforyou.org.au/api/v1`), the mySociety-lineage project that is
//      the Australian analogue of TheyWorkForYou. JSON, but it requires a free
//      API key (register at https://theyvoteforyou.org.au/help/data). Handled
//      the same way `LegiScanService` handles its key: without one, the member
//      and division calls throw `.missingAPIKey` and the eventual UI shows an
//      empty state rather than crashing.
//
//    • Bills — the Federal Register of Legislation API
//      (`api.prod.legislation.gov.au/v1`), a keyless REST/JSON service that
//      carries Bills alongside Acts and legislative instruments.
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
//  NOTE: unlike the UK / Canada / Ireland scaffolds, the endpoint shapes below
//  are modelled from each provider's published API documentation and were NOT
//  verified against a live response in the environment this file was written
//  in. The "wire the service into a minimal UI" subtask on the standing task
//  must do a live-verification pass (field names, envelope shape, pagination)
//  before relying on these mappings.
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
    private static let registerBase = "https://api.prod.legislation.gov.au/v1"

    enum ServiceError: LocalizedError {
        case missingAPIKey
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "No TheyVoteForYou API key configured."
            case .badURL:
                "Could not build an Australian parliament API request."
            case .badResponse(let code):
                "The Australian parliament API returned HTTP \(code)."
            case .decodeFailed:
                "The Australian parliament API returned an unexpected response."
            }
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

    /// The most recently updated bills before the Parliament, most-recent first.
    ///
    /// - Parameter limit: how many bills to keep after sorting.
    func recentBills(limit: Int = 40) async throws -> [AustraliaBill] {
        var components = URLComponents(string: "\(Self.registerBase)/titles")!
        components.queryItems = [
            URLQueryItem(name: "collection", value: "Bill"),
            URLQueryItem(name: "sort", value: "-lastModified"),
            URLQueryItem(name: "page[size]", value: String(max(limit, 50))),
        ]

        let payload = try await fetch(AUSTitleListDTO.self, url: components.url)
        let bills = (payload.data ?? []).compactMap { AustraliaBill(dto: $0) }
        let sorted = bills.sorted { ($0.lastUpdated ?? .distantPast) > ($1.lastUpdated ?? .distantPast) }
        return Array(sorted.prefix(limit))
    }

    /// Full detail for one bill, identified by its Federal Register ID.
    func billDetail(registerID: String) async throws -> AustraliaBill {
        guard let encoded = registerID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            throw ServiceError.badURL
        }
        let url = URL(string: "\(Self.registerBase)/titles/\(encoded)")

        let payload = try await fetch(AUSTitleDetailDTO.self, url: url)
        guard let dto = payload.data, let bill = AustraliaBill(dto: dto) else {
            throw ServiceError.decodeFailed
        }
        return bill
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
// array / `nil` rather than throwing.

extension AustraliaParliamentService {
    /// Decodes a TheyVoteForYou `/people` payload into roster rows for the
    /// given chamber, matching what `currentMembers(chamber:)` maps through.
    static func decodeMembers(_ data: Data, chamber: AustraliaChamber) -> [AustraliaMember] {
        guard let people = try? JSONDecoder().decode([AUSPersonDTO].self, from: data) else { return [] }
        return people.compactMap { AustraliaMember(dto: $0, chamber: chamber) }
    }

    /// Decodes a Federal Register `/titles` list page into feed rows (without
    /// the recency sort / limit `recentBills(limit:)` then applies).
    static func decodeBills(_ data: Data) -> [AustraliaBill] {
        guard let payload = try? JSONDecoder().decode(AUSTitleListDTO.self, from: data) else { return [] }
        return (payload.data ?? []).compactMap { AustraliaBill(dto: $0) }
    }

    /// Decodes a Federal Register `/titles/{id}` response into a single bill.
    static func decodeBillDetail(_ data: Data) -> AustraliaBill? {
        guard let payload = try? JSONDecoder().decode(AUSTitleDetailDTO.self, from: data),
              let dto = payload.data else { return nil }
        return AustraliaBill(dto: dto)
    }

    /// Decodes a TheyVoteForYou `/divisions` list page into tally-only rows.
    static func decodeDivisions(_ data: Data, chamber: AustraliaChamber) -> [AustraliaDivision] {
        guard let rows = try? JSONDecoder().decode([AUSDivisionSummaryDTO].self, from: data) else { return [] }
        return rows.map { AustraliaDivision(summary: $0, chamber: chamber) }
    }

    /// Decodes a TheyVoteForYou `/divisions/{id}` response into a division with
    /// its per-member Aye/No breakdown.
    static func decodeDivisionDetail(_ data: Data) -> AustraliaDivision? {
        guard let dto = try? JSONDecoder().decode(AUSDivisionDetailDTO.self, from: data) else { return nil }
        return AustraliaDivision(detail: dto)
    }
}

// MARK: - Date parsing

/// Federal Register timestamps are ISO-8601 (`2024-11-27T00:00:00Z`);
/// TheyVoteForYou dates are bare `yyyy-MM-dd`. This tries both and returns
/// `nil` rather than throwing so one odd row can't fail a page.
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

private struct AUSPersonDTO: Decodable {
    let id: Int?
    let latestMemberName: String?
    let latestMember: AUSMembershipDTO?
}

private struct AUSMembershipDTO: Decodable {
    let id: Int?
    let name: AUSNameDTO?
    let electorate: String?
    let house: String?
    let party: String?
    let state: String?
}

private struct AUSNameDTO: Decodable {
    let first: String?
    let last: String?
}

// MARK: TheyVoteForYou — divisions

private struct AUSDivisionSummaryDTO: Decodable {
    let id: Int?
    let name: String?
    let date: String?
    let house: String?
    let ayeVotes: Int?
    let noVotes: Int?
    let possibleTurnout: Int?
}

private struct AUSDivisionDetailDTO: Decodable {
    let id: Int?
    let name: String?
    let date: String?
    let house: String?
    let ayeVotes: Int?
    let noVotes: Int?
    let summary: String?
    let votes: [AUSMemberVoteDTO]?
}

private struct AUSMemberVoteDTO: Decodable {
    let vote: String?
    let member: AUSVoteMemberDTO?
}

private struct AUSVoteMemberDTO: Decodable {
    let id: Int?
    let name: String?
    let electorate: String?
    let party: String?
}

// MARK: Federal Register of Legislation — titles

private struct AUSTitleListDTO: Decodable {
    let data: [AUSTitleDTO]?
}

private struct AUSTitleDetailDTO: Decodable {
    let data: AUSTitleDTO?
}

private struct AUSTitleDTO: Decodable {
    let id: String?
    let name: String?
    let longTitle: String?
    let collection: String?
    let originatingHouse: String?
    let portfolio: String?
    let status: String?
    let assentDate: String?
    let introducedDate: String?
    let lastModified: String?
}

// MARK: - Mapping

private extension AustraliaMember {
    /// - Returns: `nil` when the person has no current membership in `chamber`
    ///   or is missing the fields a roster row needs.
    init?(dto: AUSPersonDTO, chamber: AustraliaChamber) {
        guard let personID = dto.id, let membership = dto.latestMember else { return nil }
        guard AustraliaChamber(code: membership.house) == chamber else { return nil }

        let name = dto.latestMemberName
            ?? [membership.name?.first, membership.name?.last].compactMap { $0 }.joined(separator: " ")
        guard !name.isEmpty else { return nil }

        self.init(
            name: name,
            party: membership.party.flatMap { $0.isEmpty ? nil : $0 } ?? "Independent",
            chamber: chamber,
            electorate: (chamber == .house) ? membership.electorate.flatMap { $0.isEmpty ? nil : $0 } : nil,
            state: membership.state.flatMap { $0.isEmpty ? nil : $0 },
            personID: personID
        )
    }
}

private extension AustraliaBill {
    init?(dto: AUSTitleDTO) {
        guard let registerID = dto.id, !registerID.isEmpty,
              let title = dto.name, !title.isEmpty else { return nil }

        let status = dto.status?.trimmingCharacters(in: .whitespacesAndNewlines)
        let assented = dto.assentDate?.isEmpty == false
            || status?.lowercased().contains("assent") == true

        self.init(
            registerID: registerID,
            title: title,
            summary: dto.longTitle.flatMap { $0.isEmpty ? nil : $0 },
            originatingChamber: AustraliaChamber(code: dto.originatingHouse),
            portfolio: dto.portfolio.flatMap { $0.isEmpty ? nil : $0 },
            currentStage: status.flatMap { $0.isEmpty ? nil : $0 },
            isAssented: assented,
            introducedDate: AustraliaParliamentDate.parse(dto.introducedDate),
            lastUpdated: AustraliaParliamentDate.parse(dto.lastModified)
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
            guard let member = row.member, let id = member.id else { return nil }
            let position: AustraliaVotePosition = (row.vote?.lowercased() == "aye") ? .aye : .no
            return AustraliaMemberVote(
                id: id,
                name: member.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Member",
                position: position
            )
        }

        self.init(
            divisionID: dto.id ?? 0,
            chamber: AustraliaChamber(code: dto.house),
            name: dto.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Division",
            outcome: dto.summary.flatMap { $0.isEmpty ? nil : $0 },
            date: AustraliaParliamentDate.parse(dto.date),
            ayeCount: dto.ayeVotes ?? votes.filter { $0.position == .aye }.count,
            noCount: dto.noVotes ?? votes.filter { $0.position == .no }.count,
            memberVotes: votes
        )
    }
}
