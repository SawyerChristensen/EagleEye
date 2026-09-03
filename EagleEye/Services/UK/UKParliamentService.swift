//
//  UKParliamentService.swift
//  EagleEye
//
//  A thin client for the UK Parliament's public APIs, mirroring how
//  `CongressService` consumes Congress.gov. All three endpoints are keyless
//  JSON, so unlike `CongressService` there is no API-key resolution to do:
//
//    • members-api.parliament.uk    — sitting MPs / Lords, parties, constituencies
//    • bills-api.parliament.uk      — bills and their stages
//    • commonsvotes-api.parliament.uk — recorded Commons divisions (roll calls)
//
//  Scaffolding for the "implement Politica for the United Kingdom" expansion
//  (see `docs/InternationalExpansion.md`). Nothing wires these methods into the
//  UI yet — that is the next subtask on the standing "another country" task.
//

import Foundation

/// Loads members, bills, and Commons divisions from the UK Parliament APIs.
struct UKParliamentService {
    var session: URLSession = NetworkingSession.shared

    private static let membersBase = "https://members-api.parliament.uk"
    private static let billsBase = "https://bills-api.parliament.uk"
    private static let votesBase = "https://commonsvotes-api.parliament.uk"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build a UK Parliament API request."
            case .badResponse(let code):
                "The UK Parliament API returned HTTP \(code)."
            }
        }
    }

    // MARK: - Members

    /// The current members of the given house, newest membership first. The
    /// members-api `Search` endpoint pages 20 at a time; this walks every page.
    ///
    /// - Parameter house: `.commons` for sitting MPs, `.lords` for the Lords.
    func currentMembers(house: UKHouse) async throws -> [UKMember] {
        let pageSize = 20
        var skip = 0
        var members: [UKMember] = []

        while true {
            var components = URLComponents(string: "\(Self.membersBase)/api/Members/Search")!
            components.queryItems = [
                URLQueryItem(name: "House", value: String(house.rawValue)),
                URLQueryItem(name: "IsCurrentMember", value: "true"),
                URLQueryItem(name: "skip", value: String(skip)),
                URLQueryItem(name: "take", value: String(pageSize)),
            ]

            let payload = try await fetch(UKMemberSearchResponse.self, url: components.url)
            let page = payload.items.compactMap { UKMember(dto: $0.value) }
            members += page

            guard payload.items.count == pageSize else { break }
            skip += pageSize
        }

        return members
    }

    /// The sitting MP for a named Commons constituency, or `nil` if the name
    /// doesn't resolve to a current seat. Uses the members-api constituency
    /// search (which is fuzzy) and keeps the row whose name matches exactly,
    /// falling back to the first hit.
    func member(forConstituency name: String) async throws -> UKMember? {
        var components = URLComponents(string: "\(Self.membersBase)/api/Location/Constituency/Search")!
        components.queryItems = [
            URLQueryItem(name: "searchText", value: name),
            URLQueryItem(name: "skip", value: "0"),
            URLQueryItem(name: "take", value: "20"),
        ]

        let payload = try await fetch(UKConstituencySearchResponse.self, url: components.url)
        let match = payload.items.first {
            $0.value.name?.localizedCaseInsensitiveCompare(name) == .orderedSame
        } ?? payload.items.first
        guard let memberDTO = match?.value.currentRepresentation?.member?.value else { return nil }
        return UKMember(dto: memberDTO)
    }

    // MARK: - Bills

    /// The most recently updated bills before Parliament, most-recent first.
    func recentBills(take: Int = 30, skip: Int = 0) async throws -> [UKBill] {
        var components = URLComponents(string: "\(Self.billsBase)/api/v1/Bills")!
        components.queryItems = [
            URLQueryItem(name: "SortOrder", value: "DateUpdatedDescending"),
            URLQueryItem(name: "Skip", value: String(skip)),
            URLQueryItem(name: "Take", value: String(take)),
        ]

        let payload = try await fetch(UKBillListResponse.self, url: components.url)
        return payload.items.compactMap { UKBill(dto: $0) }
    }

    /// Full detail for one bill, including its long-title summary.
    func billDetail(id parliamentID: Int) async throws -> UKBill {
        let url = URL(string: "\(Self.billsBase)/api/v1/Bills/\(parliamentID)")
        let dto = try await fetch(UKBillDetailDTO.self, url: url)
        guard let bill = UKBill(detailDTO: dto) else { throw ServiceError.badResponse(-1) }
        return bill
    }

    // MARK: - Divisions (Commons roll-call votes)

    /// The most recent recorded Commons divisions, most-recent first. Tallies
    /// only — call `divisionDetail(id:)` for the per-member breakdown.
    func recentDivisions(take: Int = 20) async throws -> [UKDivision] {
        var components = URLComponents(string: "\(Self.votesBase)/data/divisions.json/search")!
        components.queryItems = [
            URLQueryItem(name: "take", value: String(take)),
        ]

        let dtos = try await fetch([UKDivisionSummaryDTO].self, url: components.url)
        return dtos.map { UKDivision(summaryDTO: $0) }
    }

    /// One division with every member's recorded Aye/No position.
    func divisionDetail(id parliamentID: Int) async throws -> UKDivision {
        let url = URL(string: "\(Self.votesBase)/data/division/\(parliamentID).json")
        let dto = try await fetch(UKDivisionDetailDTO.self, url: url)
        return UKDivision(detailDTO: dto)
    }

    // MARK: - Request plumbing

    /// Performs a GET and decodes the JSON body, mirroring
    /// `StateLegislatorService.fetch(_:url:)`.
    private func fetch<T: Decodable>(_ type: T.Type, url: URL?) async throws -> T {
        guard let url else { throw ServiceError.badURL }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }

        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `HistoricalStockPriceService.parseChartJSON`: the DTOs stay
// file-private, but the decode + mapping path each endpoint runs is reachable
// from `UKParliamentServiceTests` without a live network fixture. Malformed
// input yields an empty array / `nil` rather than throwing, so one bad page
// can't crash a caller.

extension UKParliamentService {
    /// Decodes a members-api `Search` page into roster rows.
    static func decodeMembers(_ data: Data) -> [UKMember] {
        guard let payload = try? JSONDecoder().decode(UKMemberSearchResponse.self, from: data) else { return [] }
        return payload.items.compactMap { UKMember(dto: $0.value) }
    }

    /// Decodes a bills-api list page into feed rows.
    static func decodeBills(_ data: Data) -> [UKBill] {
        guard let payload = try? JSONDecoder().decode(UKBillListResponse.self, from: data) else { return [] }
        return payload.items.compactMap { UKBill(dto: $0) }
    }

    /// Decodes a single bills-api `Bills/{id}` record, including its long-title summary.
    static func decodeBillDetail(_ data: Data) -> UKBill? {
        guard let dto = try? JSONDecoder().decode(UKBillDetailDTO.self, from: data) else { return nil }
        return UKBill(detailDTO: dto)
    }

    /// Decodes a commonsvotes-api `divisions.json/search` page into tally-only divisions.
    static func decodeDivisions(_ data: Data) -> [UKDivision] {
        guard let dtos = try? JSONDecoder().decode([UKDivisionSummaryDTO].self, from: data) else { return [] }
        return dtos.map { UKDivision(summaryDTO: $0) }
    }

    /// Decodes a single commonsvotes-api `division/{id}.json` record with its per-member lobbies.
    static func decodeDivisionDetail(_ data: Data) -> UKDivision? {
        guard let dto = try? JSONDecoder().decode(UKDivisionDetailDTO.self, from: data) else { return nil }
        return UKDivision(detailDTO: dto)
    }
}

// MARK: - Date parsing

/// The Parliament APIs return ISO-8601-ish timestamps with no timezone and,
/// inconsistently, with or without fractional seconds (e.g. "2024-05-20T00:00:00"
/// or "2024-05-20T13:14:15.123"). This tries the handful of shapes seen in the
/// wild and returns `nil` rather than throwing so one odd row can't fail a page.
enum UKParliamentDate {
    private static let formatters: [DateFormatter] = {
        ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"].map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "Europe/London")
            f.dateFormat = format
            return f
        }
    }()

    static func parse(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        for formatter in formatters {
            if let date = formatter.date(from: raw) { return date }
        }
        return ISO8601DateFormatter().date(from: raw)
    }
}

// MARK: - Wire format
//
// All DTOs are `UK`-prefixed and file-private so they can't collide with the
// similarly-named Congress.gov wire-format types (`BillListResponse`, etc.) in
// `CongressService+WireFormat.swift`.

private struct UKMemberSearchResponse: Decodable {
    let items: [UKMemberItemDTO]
}

private struct UKMemberItemDTO: Decodable {
    let value: UKMemberValueDTO
}

private struct UKMemberValueDTO: Decodable {
    let id: Int
    let nameDisplayAs: String?
    let latestParty: UKPartyDTO?
    let latestHouseMembership: UKHouseMembershipDTO?
    let thumbnailUrl: String?
}

private struct UKPartyDTO: Decodable {
    let name: String?
    let abbreviation: String?
}

private struct UKHouseMembershipDTO: Decodable {
    let membershipFrom: String?
    let house: Int?
    let membershipStartDate: String?
}

private struct UKConstituencySearchResponse: Decodable {
    let items: [UKConstituencyItemDTO]
}

private struct UKConstituencyItemDTO: Decodable {
    let value: UKConstituencyValueDTO
}

private struct UKConstituencyValueDTO: Decodable {
    let name: String?
    let currentRepresentation: UKCurrentRepresentationDTO?
}

private struct UKCurrentRepresentationDTO: Decodable {
    /// Nested the same way the members search wraps a member: `{ "value": { … } }`.
    let member: UKMemberItemDTO?
}

private struct UKBillListResponse: Decodable {
    let items: [UKBillSummaryDTO]
}

private struct UKBillSummaryDTO: Decodable {
    let billId: Int
    let shortTitle: String?
    let currentStage: UKBillStageDTO?
    let originatingHouse: String?
    let isAct: Bool?
    let lastUpdate: String?
}

private struct UKBillStageDTO: Decodable {
    let description: String?
}

private struct UKBillDetailDTO: Decodable {
    let billId: Int
    let shortTitle: String?
    let longTitle: String?
    let currentStage: UKBillStageDTO?
    let originatingHouse: String?
    let isAct: Bool?
    let lastUpdate: String?
}

private struct UKDivisionSummaryDTO: Decodable {
    let DivisionId: Int
    let Date: String?
    let Title: String?
    let AyeCount: Int?
    let NoCount: Int?
}

private struct UKDivisionDetailDTO: Decodable {
    let DivisionId: Int
    let Date: String?
    let Title: String?
    let AyeCount: Int?
    let NoCount: Int?
    let Ayes: [UKDivisionMemberDTO]?
    let Noes: [UKDivisionMemberDTO]?
}

private struct UKDivisionMemberDTO: Decodable {
    let MemberId: Int
    let Name: String?
    let Party: String?
}

// MARK: - Mapping

private extension UKMember {
    /// - Returns: `nil` when the entry lacks the fields a roster row needs.
    init?(dto: UKMemberValueDTO) {
        guard let name = dto.nameDisplayAs, !name.isEmpty else { return nil }
        let house = UKHouse(rawValue: dto.latestHouseMembership?.house ?? 1) ?? .commons
        let constituency = house == .commons ? dto.latestHouseMembership?.membershipFrom : nil

        self.init(
            name: name,
            party: dto.latestParty?.name ?? "Unknown",
            partyAbbreviation: dto.latestParty?.abbreviation,
            house: house,
            constituency: constituency,
            membershipStart: UKParliamentDate.parse(dto.latestHouseMembership?.membershipStartDate),
            parliamentID: dto.id,
            thumbnailURL: dto.thumbnailUrl.flatMap(URL.init(string:))
        )
    }
}

private extension UKHouse {
    /// Maps the APIs' string house names ("Commons" / "Lords") onto the enum.
    init(name: String?) {
        self = name?.lowercased().contains("lords") == true ? .lords : .commons
    }
}

private extension UKBill {
    init?(dto: UKBillSummaryDTO) {
        guard let title = dto.shortTitle, !title.isEmpty else { return nil }
        self.init(
            title: title,
            summary: nil,
            currentStage: dto.currentStage?.description,
            originatingHouse: UKHouse(name: dto.originatingHouse),
            isAct: dto.isAct ?? false,
            lastUpdated: UKParliamentDate.parse(dto.lastUpdate),
            parliamentID: dto.billId
        )
    }

    init?(detailDTO dto: UKBillDetailDTO) {
        guard let title = dto.shortTitle, !title.isEmpty else { return nil }
        self.init(
            title: title,
            summary: dto.longTitle,
            currentStage: dto.currentStage?.description,
            originatingHouse: UKHouse(name: dto.originatingHouse),
            isAct: dto.isAct ?? false,
            lastUpdated: UKParliamentDate.parse(dto.lastUpdate),
            parliamentID: dto.billId
        )
    }
}

private extension UKDivision {
    init(summaryDTO dto: UKDivisionSummaryDTO) {
        self.init(
            title: dto.Title ?? "Division \(dto.DivisionId)",
            date: UKParliamentDate.parse(dto.Date),
            ayeCount: dto.AyeCount ?? 0,
            noCount: dto.NoCount ?? 0,
            memberVotes: [],
            parliamentID: dto.DivisionId
        )
    }

    init(detailDTO dto: UKDivisionDetailDTO) {
        let ayes = (dto.Ayes ?? []).map { UKMemberVote(dto: $0, lobby: .aye) }
        let noes = (dto.Noes ?? []).map { UKMemberVote(dto: $0, lobby: .no) }
        self.init(
            title: dto.Title ?? "Division \(dto.DivisionId)",
            date: UKParliamentDate.parse(dto.Date),
            ayeCount: dto.AyeCount ?? ayes.count,
            noCount: dto.NoCount ?? noes.count,
            memberVotes: ayes + noes,
            parliamentID: dto.DivisionId
        )
    }
}

private extension UKMemberVote {
    init(dto: UKDivisionMemberDTO, lobby: UKDivisionLobby) {
        self.init(
            id: String(dto.MemberId),
            name: dto.Name ?? "Member \(dto.MemberId)",
            party: dto.Party ?? "Unknown",
            lobby: lobby
        )
    }
}
