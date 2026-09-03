//
//  OireachtasService.swift
//  EagleEye
//
//  A thin client for the Oireachtas (Irish Parliament) Open Data API at
//  `api.oireachtas.ie`, mirroring how `CongressService` consumes Congress.gov and
//  how `UKParliamentService` / `CanadaParliamentService` consume their national
//  sources. One clean, keyless JSON API covers everything the app needs:
//
//    • /v1/houses      — resolves the current Dáil / Seanad term number
//    • /v1/members     — sitting TDs / Senators, parties, constituencies
//    • /v1/legislation — bills, stages, sponsors, long titles
//    • /v1/divisions   — recorded divisions with inline per-member Tá/Níl/Staon
//
//  Every endpoint shape below was verified live against the current 34th Dáil /
//  27th Seanad. Scaffolding for the "implement Politica for Ireland" expansion
//  (see `docs/InternationalExpansion.md`); nothing wires these methods into the
//  UI yet.
//

import Foundation

/// Loads members, bills, and divisions from the Oireachtas Open Data API.
struct OireachtasService {
    var session: URLSession = NetworkingSession.shared

    private static let base = "https://api.oireachtas.ie/v1"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build an Oireachtas API request."
            case .badResponse(let code):
                "The Oireachtas API returned HTTP \(code)."
            case .decodeFailed:
                "The Oireachtas API returned an unexpected response."
            }
        }
    }

    // MARK: - Members

    /// The current sitting members of the given house, sorted by surname.
    ///
    /// Resolves the current term number from `/houses` (the roster endpoint needs
    /// `house_no` — a bare date filter returns nothing), then pages `/members`.
    ///
    /// - Parameter house: `.dail` for TDs, `.seanad` for Senators.
    func currentMembers(house: IrelandHouse = .dail) async throws -> [IrelandMember] {
        let term = try await currentTermNumber(house: house)

        let pageSize = 50
        var skip = 0
        var members: [IrelandMember] = []

        while true {
            var components = URLComponents(string: "\(Self.base)/members")!
            components.queryItems = [
                URLQueryItem(name: "chamber", value: house.apiCode),
                URLQueryItem(name: "house_no", value: String(term)),
                URLQueryItem(name: "limit", value: String(pageSize)),
                URLQueryItem(name: "skip", value: String(skip)),
            ]

            let payload = try await fetch(OIRListResponse<OIRMemberResultDTO>.self, url: components.url)
            let page = payload.results.compactMap { IrelandMember(dto: $0.member, house: house, term: term) }
            members += page

            guard payload.results.count == pageSize else { break }
            skip += pageSize
        }

        return members.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// The sitting TD for a named Dáil constituency, or `nil` if the name doesn't
    /// resolve to a current seat. The members endpoint has no per-constituency
    /// filter, so this scans the full roster; names are compared with dashes and
    /// diacritics normalized away, since a boundary dataset and the roster may
    /// punctuate them differently (mirrors `CanadaParliamentService`).
    func member(forConstituency name: String) async throws -> IrelandMember? {
        let target = Self.normalizedName(name)
        return try await currentMembers(house: .dail).first {
            guard let constituency = $0.constituency else { return false }
            return Self.normalizedName(constituency) == target
        }
    }

    // MARK: - Bills

    /// The most recently updated bills before the Oireachtas, most-recent first.
    ///
    /// - Parameter limit: how many bills to keep after sorting.
    func recentBills(limit: Int = 40) async throws -> [IrelandBill] {
        var components = URLComponents(string: "\(Self.base)/legislation")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: String(max(limit, 50))),
        ]

        let payload = try await fetch(OIRListResponse<OIRBillResultDTO>.self, url: components.url)
        let bills = payload.results.compactMap { IrelandBill(dto: $0.bill) }
        let sorted = bills.sorted { ($0.lastUpdated ?? .distantPast) > ($1.lastUpdated ?? .distantPast) }
        return Array(sorted.prefix(limit))
    }

    /// Full detail for one bill, including its long-title summary. A bill is
    /// identified by its number + year.
    func billDetail(year: String, number: String) async throws -> IrelandBill {
        var components = URLComponents(string: "\(Self.base)/legislation")!
        components.queryItems = [
            URLQueryItem(name: "bill_year", value: year),
            URLQueryItem(name: "bill_no", value: number),
            URLQueryItem(name: "limit", value: "1"),
        ]

        let payload = try await fetch(OIRListResponse<OIRBillResultDTO>.self, url: components.url)
        guard let dto = payload.results.first?.bill, let bill = IrelandBill(dto: dto) else {
            throw ServiceError.decodeFailed
        }
        return bill
    }

    // MARK: - Divisions (roll-call votes)

    /// The most recent recorded divisions, most-recent first. The list response
    /// already carries each division's full Tá/Níl/Staon membership, so the
    /// returned models are fully populated — there is no separate detail call.
    ///
    /// - Parameter limit: how many divisions to keep after sorting.
    func recentDivisions(limit: Int = 40) async throws -> [IrelandDivision] {
        var components = URLComponents(string: "\(Self.base)/divisions")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: String(max(limit, 50))),
        ]

        let payload = try await fetch(OIRListResponse<OIRDivisionResultDTO>.self, url: components.url)
        let divisions = payload.results.map { IrelandDivision(dto: $0.division) }
        let sorted = divisions.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        return Array(sorted.prefix(limit))
    }

    // MARK: - Term resolution

    /// The number of the current term of the given house, e.g. 34 for the Dáil.
    private func currentTermNumber(house: IrelandHouse) async throws -> Int {
        var components = URLComponents(string: "\(Self.base)/houses")!
        components.queryItems = [
            URLQueryItem(name: "chamber", value: house.apiCode),
            URLQueryItem(name: "limit", value: "1"),
        ]

        let payload = try await fetch(OIRListResponse<OIRHouseResultDTO>.self, url: components.url)
        guard let raw = payload.results.first?.house.houseNo, let number = Int(raw) else {
            throw ServiceError.decodeFailed
        }
        return number
    }

    // MARK: - Request plumbing

    /// Lowercases, strips diacritics, and flattens every dash / apostrophe / dot
    /// to a single space so "Dún Laoghaire" and "Dun-Laoghaire" compare equal.
    private static func normalizedName(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let spaced = folded.replacingOccurrences(
            of: "[\\-\\u2010-\\u2015]+", with: " ", options: .regularExpression
        )
        return spaced.split(whereSeparator: { $0 == " " || $0 == "'" || $0 == "." })
            .joined(separator: " ")
    }

    /// Performs a GET and decodes the JSON body, mirroring
    /// `UKParliamentService.fetch(_:url:)`.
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
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `UKParliamentService` / `CanadaParliamentService`: the DTOs stay
// file-private, but the decode + mapping path each endpoint runs is reachable
// from `OireachtasServiceTests` without a live network fixture. Malformed input
// yields an empty array / `nil` rather than throwing, so one bad page can't
// crash a caller.

extension OireachtasService {
    /// Decodes a `/members` page into roster rows for the given house/term,
    /// matching what `currentMembers(house:)` maps each page through.
    static func decodeMembers(_ data: Data, house: IrelandHouse, term: Int) -> [IrelandMember] {
        guard let payload = try? JSONDecoder().decode(OIRListResponse<OIRMemberResultDTO>.self, from: data) else { return [] }
        return payload.results.compactMap { IrelandMember(dto: $0.member, house: house, term: term) }
    }

    /// Decodes a `/legislation` list page into feed rows (without the recency
    /// sort / limit `recentBills(limit:)` then applies).
    static func decodeBills(_ data: Data) -> [IrelandBill] {
        guard let payload = try? JSONDecoder().decode(OIRListResponse<OIRBillResultDTO>.self, from: data) else { return [] }
        return payload.results.compactMap { IrelandBill(dto: $0.bill) }
    }

    /// Decodes a `bill_year` + `bill_no` filtered `/legislation` response into a
    /// single bill, including its long-title summary.
    static func decodeBillDetail(_ data: Data) -> IrelandBill? {
        guard let payload = try? JSONDecoder().decode(OIRListResponse<OIRBillResultDTO>.self, from: data),
              let dto = payload.results.first?.bill else { return nil }
        return IrelandBill(dto: dto)
    }

    /// Decodes a `/divisions` page into fully-populated divisions — the list
    /// response already carries each division's per-member Tá/Níl/Staon tally.
    static func decodeDivisions(_ data: Data) -> [IrelandDivision] {
        guard let payload = try? JSONDecoder().decode(OIRListResponse<OIRDivisionResultDTO>.self, from: data) else { return [] }
        return payload.results.map { IrelandDivision(dto: $0.division) }
    }
}

// MARK: - Date parsing

/// The Oireachtas API returns either a bare "yyyy-MM-dd" or a full ISO-8601
/// timestamp with an offset (e.g. "2026-07-24T09:18:16.060000+00:00"). This
/// tries both and returns `nil` rather than throwing so one odd row can't fail a
/// page.
enum OireachtasDate {
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Dublin")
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
// All DTOs are `OIR`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. Every field is optional
// so a schema addition on the API's end can't break decoding. The API wraps a
// list in `{ "results": [ { "<kind>": { … } } ] }`, so `OIRListResponse` is
// generic over the per-row wrapper.

private struct OIRListResponse<Result: Decodable>: Decodable {
    let results: [Result]
}

// MARK: Members

private struct OIRMemberResultDTO: Decodable {
    let member: OIRMemberDTO
}

private struct OIRMemberDTO: Decodable {
    let fullName: String?
    let memberCode: String?
    let memberships: [OIRMembershipWrapperDTO]?
}

private struct OIRMembershipWrapperDTO: Decodable {
    let membership: OIRMembershipDTO
}

private struct OIRMembershipDTO: Decodable {
    let house: OIRHouseDTO?
    let parties: [OIRPartyWrapperDTO]?
    let represents: [OIRRepresentWrapperDTO]?
    let dateRange: OIRDateRangeDTO?
}

private struct OIRPartyWrapperDTO: Decodable {
    let party: OIRNamedDTO
}

private struct OIRRepresentWrapperDTO: Decodable {
    let represent: OIRRepresentDTO
}

private struct OIRRepresentDTO: Decodable {
    let showAs: String?
    let representType: String?
}

private struct OIRDateRangeDTO: Decodable {
    let start: String?
    let end: String?
}

// MARK: Houses

private struct OIRHouseResultDTO: Decodable {
    let house: OIRHouseDTO
}

private struct OIRHouseDTO: Decodable {
    let houseCode: String?
    let houseNo: String?
}

// MARK: Bills

private struct OIRBillResultDTO: Decodable {
    let bill: OIRBillDTO
}

private struct OIRBillDTO: Decodable {
    let billNo: String?
    let billYear: String?
    let shortTitleEn: String?
    let longTitleEn: String?
    let status: String?
    let source: String?
    let lastUpdated: String?
    let act: OIRActDTO?
    let originHouse: OIRNamedDTO?
    let mostRecentStage: OIRMostRecentStageDTO?
    let sponsors: [OIRSponsorWrapperDTO]?
}

private struct OIRActDTO: Decodable {
    let uri: String?
}

private struct OIRMostRecentStageDTO: Decodable {
    let event: OIRStageEventDTO?
}

private struct OIRStageEventDTO: Decodable {
    let showAs: String?
}

private struct OIRSponsorWrapperDTO: Decodable {
    let sponsor: OIRSponsorDTO
}

private struct OIRSponsorDTO: Decodable {
    let isPrimary: Bool?
    let by: OIRNamedDTO?
}

// MARK: Divisions

private struct OIRDivisionResultDTO: Decodable {
    let division: OIRDivisionDTO
}

private struct OIRDivisionDTO: Decodable {
    let voteId: String?
    let date: String?
    let datetime: String?
    let isBill: Bool?
    let outcome: String?
    let house: OIRHouseDTO?
    let subject: OIRSubjectDTO?
    let tallies: OIRTalliesDTO?
}

private struct OIRSubjectDTO: Decodable {
    let showAs: String?
}

private struct OIRTalliesDTO: Decodable {
    let taVotes: OIRTallyDTO?
    let nilVotes: OIRTallyDTO?
    let staonVotes: OIRTallyDTO?
}

private struct OIRTallyDTO: Decodable {
    let tally: Int?
    let members: [OIRTallyMemberWrapperDTO]?
}

private struct OIRTallyMemberWrapperDTO: Decodable {
    let member: OIRTallyMemberDTO
}

private struct OIRTallyMemberDTO: Decodable {
    let showAs: String?
    let memberCode: String?
}

/// A `{ "showAs": "…" }` object, reused wherever the API names something inline.
private struct OIRNamedDTO: Decodable {
    let showAs: String?
}

// MARK: - Mapping

private extension IrelandMember {
    /// - Parameter term: the house-term number the roster was fetched for, used
    ///   to pick the right membership row when a person has served more than once.
    /// - Returns: `nil` when the entry lacks the fields a roster row needs.
    init?(dto: OIRMemberDTO, house: IrelandHouse, term: Int) {
        guard let name = dto.fullName, !name.isEmpty,
              let code = dto.memberCode, !code.isEmpty else { return nil }

        let memberships = dto.memberships?.map(\.membership) ?? []
        let membership = memberships.first { $0.house?.houseNo == String(term) } ?? memberships.first

        let party = membership?.parties?.last?.party.showAs
            ?? membership?.parties?.first?.party.showAs
            ?? "Independent"

        let constituency = membership?.represents?
            .first { ($0.represent.representType ?? "").lowercased() == "constituency" }?
            .represent.showAs

        self.init(
            name: name,
            party: party,
            house: house,
            constituency: (house == .dail) ? constituency : nil,
            membershipStart: OireachtasDate.parse(membership?.dateRange?.start),
            memberCode: code
        )
    }
}

private extension IrelandBill {
    init?(dto: OIRBillDTO) {
        guard let billNo = dto.billNo, !billNo.isEmpty,
              let billYear = dto.billYear, !billYear.isEmpty else { return nil }

        let short = dto.shortTitleEn?.trimmingCharacters(in: .whitespacesAndNewlines)
        let long = Self.strippingHTML(dto.longTitleEn)
        guard let title = [short, long].compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return nil }

        let primarySponsor = (dto.sponsors?.first { $0.sponsor.isPrimary == true } ?? dto.sponsors?.first)?
            .sponsor.by?.showAs

        self.init(
            billNo: billNo,
            billYear: billYear,
            title: title,
            summary: long.flatMap { $0.isEmpty ? nil : $0 },
            status: dto.status.flatMap { $0.isEmpty ? nil : $0 },
            currentStage: dto.mostRecentStage?.event?.showAs.flatMap { $0.isEmpty ? nil : $0 },
            sponsor: primarySponsor.flatMap { $0.isEmpty ? nil : $0 },
            source: dto.source.flatMap { $0.isEmpty ? nil : $0 },
            originatingHouse: IrelandHouse(code: dto.originHouse?.showAs),
            isEnacted: dto.act != nil,
            lastUpdated: OireachtasDate.parse(dto.lastUpdated)
        )
    }

    /// The API's long titles are wrapped in a single `<p>…</p>` and can carry a
    /// few inline tags; this drops every tag and collapses whitespace.
    static func strippingHTML(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let noTags = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let collapsed = noTags.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension IrelandDivision {
    init(dto: OIRDivisionDTO) {
        let ta = (dto.tallies?.taVotes?.members ?? []).map { IrelandMemberVote(wrapper: $0, position: .yes) }
        let no = (dto.tallies?.nilVotes?.members ?? []).map { IrelandMemberVote(wrapper: $0, position: .no) }
        let staon = (dto.tallies?.staonVotes?.members ?? []).map { IrelandMemberVote(wrapper: $0, position: .abstain) }

        self.init(
            voteID: dto.voteId ?? "division",
            house: IrelandHouse(code: dto.house?.houseCode),
            houseNumber: dto.house?.houseNo ?? "",
            subject: dto.subject?.showAs?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Division",
            outcome: dto.outcome.flatMap { $0.isEmpty ? nil : $0 },
            date: OireachtasDate.parse(dto.datetime) ?? OireachtasDate.parse(dto.date),
            taCount: dto.tallies?.taVotes?.tally ?? ta.count,
            nilCount: dto.tallies?.nilVotes?.tally ?? no.count,
            staonCount: dto.tallies?.staonVotes?.tally ?? staon.count,
            isBill: dto.isBill ?? false,
            memberVotes: ta + no + staon
        )
    }
}

private extension IrelandMemberVote {
    init(wrapper: OIRTallyMemberWrapperDTO, position: IrelandVotePosition) {
        let name = wrapper.member.showAs?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Member"
        self.init(
            id: wrapper.member.memberCode ?? name,
            name: name,
            position: position
        )
    }
}
