//
//  CanadaParliamentService.swift
//  EagleEye
//
//  A thin client for the Parliament of Canada's public data, mirroring how
//  `CongressService` consumes Congress.gov and `UKParliamentService` consumes
//  the UK Parliament APIs. All of it is keyless, so — like `UKParliamentService`
//  — there is no API-key resolution to do:
//
//    • parl.ca/legisinfo (LEGISinfo)   — bills, stages, sponsors, summaries (JSON)
//    • ourcommons.ca members export    — sitting MPs, parties, ridings (XML)
//    • ourcommons.ca vote exports      — Commons divisions + per-member results (XML)
//
//  The member and vote feeds are XML, so this reuses the event-driven
//  `XMLParser` approach from `SenateService`. Scaffolding for the "implement
//  Politica for Canada" expansion (see `docs/InternationalExpansion.md`);
//  nothing wires these methods into the UI yet.
//

import Foundation

/// Loads members, bills, and Commons divisions from the Parliament of Canada.
struct CanadaParliamentService {
    var session: URLSession = NetworkingSession.shared

    private static let legisInfoBase = "https://www.parl.ca/legisinfo"
    private static let commonsBase = "https://www.ourcommons.ca"

    /// A browser-shaped User-Agent — the ourcommons.ca exports 302 away from a
    /// bare client, matching the header `HistoricalStockPriceService` already
    /// sends for the same reason.
    private static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build a Parliament of Canada request."
            case .badResponse(let code):
                "The Parliament of Canada data source returned HTTP \(code)."
            case .decodeFailed:
                "The Parliament of Canada data source returned an unexpected response."
            }
        }
    }

    // MARK: - Members (House of Commons)

    /// The current sitting Members of the House of Commons, sorted by surname.
    /// Reads the ourcommons.ca roster XML export in one request.
    func currentMembers() async throws -> [CanadaMember] {
        let url = URL(string: "\(Self.commonsBase)/members/en/search/xml")
        let data = try await get(url)
        return CanadaMemberParser.parse(data)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The sitting MP for a named federal riding, or `nil` if the name doesn't
    /// resolve to a current seat. The Commons roster has no per-riding endpoint,
    /// so this filters the full roster; riding names are compared with dashes
    /// and diacritics normalized away, since the Elections Canada boundary data
    /// and the ourcommons.ca roster punctuate them slightly differently.
    func member(forRiding name: String) async throws -> CanadaMember? {
        let target = Self.normalizedRiding(name)
        return try await currentMembers().first {
            guard let riding = $0.constituency else { return false }
            return Self.normalizedRiding(riding) == target
        }
    }

    /// Lowercases, strips diacritics, and flattens every dash variant (hyphen,
    /// en/em dash, the doubled "--" separator) to a single space so
    /// "Ottawa—Vanier" and "Ottawa-Vanier" compare equal.
    private static func normalizedRiding(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let spaced = folded.replacingOccurrences(
            of: "[\\-\\u2010-\\u2015]+", with: " ", options: .regularExpression
        )
        return spaced.split(whereSeparator: { $0 == " " || $0 == "'" || $0 == "." })
            .joined(separator: " ")
    }

    // MARK: - Bills (LEGISinfo)

    /// The most recently active bills before Parliament, most-recent event first.
    ///
    /// - Parameter limit: how many bills to keep after sorting.
    func recentBills(limit: Int = 40) async throws -> [CanadaBill] {
        let url = URL(string: "\(Self.legisInfoBase)/en/bills/json")
        let data = try await get(url)

        guard let dtos = try? JSONDecoder().decode([CanadaBillDTO].self, from: data) else {
            throw ServiceError.decodeFailed
        }

        let bills: [CanadaBill] = dtos.compactMap { CanadaBill(dto: $0) }
        let sorted = bills.sorted { lhs, rhs in
            (lhs.lastEvent ?? .distantPast) > (rhs.lastEvent ?? .distantPast)
        }
        return Array(sorted.prefix(limit))
    }

    /// Full detail for one bill, including its legislative summary. The number
    /// code is only unique within a parliament + session, so all three are
    /// required.
    func billDetail(number: String, parliament: Int, session sessionNumber: Int) async throws -> CanadaBill {
        let slug = number.lowercased()
        let url = URL(string: "\(Self.legisInfoBase)/en/bill/\(parliament)-\(sessionNumber)/\(slug)/json")
        let data = try await get(url)

        guard let dtos = try? JSONDecoder().decode([CanadaBillDTO].self, from: data),
              let dto = dtos.first,
              let bill = CanadaBill(dto: dto) else {
            throw ServiceError.decodeFailed
        }
        return bill
    }

    // MARK: - Divisions (Commons roll-call votes)

    /// The most recent recorded Commons divisions, most-recent first. Tallies
    /// only — call `voteDetail(...)` for the per-member breakdown.
    func recentVotes(limit: Int = 40) async throws -> [CanadaVote] {
        let url = URL(string: "\(Self.commonsBase)/members/en/votes/xml")
        let data = try await get(url)

        let summaries = CanadaVoteListParser.parse(data)
        let sorted = summaries.sorted { lhs, rhs in
            (lhs.date ?? .distantPast) > (rhs.date ?? .distantPast)
        }
        return sorted.prefix(limit).map { summary in
            CanadaVote(
                number: summary.number,
                parliamentNumber: summary.parliamentNumber,
                sessionNumber: summary.sessionNumber,
                subject: summary.subject,
                result: summary.result,
                date: summary.date,
                yeas: summary.yeas,
                nays: summary.nays,
                paired: summary.paired,
                relatedBillNumber: summary.relatedBillNumber
            )
        }
    }

    /// One division with every member's recorded Yea/Nay/Paired position.
    func voteDetail(number: Int, parliament: Int, session sessionNumber: Int) async throws -> CanadaVote {
        let listURL = URL(string: "\(Self.commonsBase)/members/en/votes/xml")
        let summary = CanadaVoteListParser.parse(try await get(listURL))
            .first { $0.number == number && $0.parliamentNumber == parliament && $0.sessionNumber == sessionNumber }

        let detailURL = URL(string:
            "\(Self.commonsBase)/members/en/votes/\(parliament)/\(sessionNumber)/\(number)/xml")
        let memberVotes = CanadaVoteDetailParser.parse(try await get(detailURL))

        return CanadaVote(
            number: number,
            parliamentNumber: parliament,
            sessionNumber: sessionNumber,
            subject: summary?.subject ?? "Division \(number)",
            result: summary?.result,
            date: summary?.date,
            yeas: summary?.yeas ?? memberVotes.filter { $0.position == .yea }.count,
            nays: summary?.nays ?? memberVotes.filter { $0.position == .nay }.count,
            paired: summary?.paired ?? memberVotes.filter { $0.position == .paired }.count,
            relatedBillNumber: summary?.relatedBillNumber,
            memberVotes: memberVotes
        )
    }

    // MARK: - Request plumbing

    /// Performs a GET with the browser-shaped User-Agent and returns the body,
    /// throwing on a non-2xx status.
    private func get(_ url: URL?) async throws -> Data {
        guard let url else { throw ServiceError.badURL }

        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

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
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs and
// XML parsers, mirroring `UKParliamentService`'s equivalents (and, further back,
// `HistoricalStockPriceService.parseChartJSON`): the DTOs / `XMLParser`
// delegates stay file-private, but the decode + mapping path each endpoint runs
// is reachable from `CanadaParliamentServiceTests` without a live network
// fixture. Malformed input yields an empty array / `nil` rather than throwing,
// so one bad page can't crash a caller.

extension CanadaParliamentService {
    /// Decodes a LEGISinfo `bills/json` array into feed rows (unsorted).
    static func decodeBills(_ data: Data) -> [CanadaBill] {
        guard let dtos = try? JSONDecoder().decode([CanadaBillDTO].self, from: data) else { return [] }
        return dtos.compactMap { CanadaBill(dto: $0) }
    }

    /// Decodes a single LEGISinfo `bill/.../json` record (still a one-element
    /// array on the wire), including its legislative summary.
    static func decodeBillDetail(_ data: Data) -> CanadaBill? {
        guard let dtos = try? JSONDecoder().decode([CanadaBillDTO].self, from: data),
              let dto = dtos.first else { return nil }
        return CanadaBill(dto: dto)
    }

    /// Decodes the ourcommons.ca `members/.../xml` roster export into members.
    static func decodeMembers(_ data: Data) -> [CanadaMember] {
        CanadaMemberParser.parse(data)
    }

    /// Decodes the ourcommons.ca `votes/xml` division-list export into
    /// tally-only divisions, mapping each list row exactly as `recentVotes`
    /// does (minus its sort + limit).
    static func decodeVotes(_ data: Data) -> [CanadaVote] {
        CanadaVoteListParser.parse(data).map { summary in
            CanadaVote(
                number: summary.number,
                parliamentNumber: summary.parliamentNumber,
                sessionNumber: summary.sessionNumber,
                subject: summary.subject,
                result: summary.result,
                date: summary.date,
                yeas: summary.yeas,
                nays: summary.nays,
                paired: summary.paired,
                relatedBillNumber: summary.relatedBillNumber
            )
        }
    }

    /// Decodes the ourcommons.ca per-division `votes/.../xml` export into the
    /// member-by-member Yea/Nay/Paired breakdown.
    static func decodeVoteDetail(_ data: Data) -> [CanadaMemberVote] {
        CanadaVoteDetailParser.parse(data)
    }
}

// MARK: - Date parsing

/// LEGISinfo and the ourcommons.ca exports return timezone-less timestamps in
/// Ottawa local time (e.g. "2026-06-18T13:00:00", or a bare "2025-04-28"). This
/// tries the shapes seen in the wild and returns `nil` rather than throwing so
/// one odd row can't fail a page.
enum CanadaParliamentDate {
    private static let formatters: [DateFormatter] = {
        ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"].map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "America/Toronto")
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

// MARK: - Wire format (LEGISinfo JSON)
//
// LEGISinfo returns a bare array of bill objects with PascalCase keys; only the
// handful of fields a feed row / detail screen needs are modelled, all optional
// so a schema addition on their end can't break decoding.

private struct CanadaBillDTO: Decodable {
    let NumberCode: String?
    let ShortTitle: String?
    let LongTitle: String?
    let StatusName: String?
    let ShortLegislativeSummary: String?
    let SponsorPersonName: String?
    let OriginatingChamberName: String?
    let IsGovernmentBill: Bool?
    let ReceivedRoyalAssent: Bool?
    let ParliamentNumber: Int?
    let SessionNumber: Int?
    let LatestBillEventDateTime: String?
}

private extension CanadaBill {
    init?(dto: CanadaBillDTO) {
        guard let number = dto.NumberCode, !number.isEmpty else { return nil }
        let short = dto.ShortTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let long = dto.LongTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let title = [short, long].compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return nil }

        self.init(
            number: number,
            title: title,
            summary: dto.ShortLegislativeSummary.flatMap { $0.isEmpty ? nil : $0 },
            status: dto.StatusName,
            sponsor: dto.SponsorPersonName.flatMap { $0.isEmpty ? nil : $0 },
            originatingChamber: CanadaChamber(name: dto.OriginatingChamberName),
            isGovernmentBill: dto.IsGovernmentBill ?? false,
            receivedRoyalAssent: dto.ReceivedRoyalAssent ?? false,
            parliamentNumber: dto.ParliamentNumber ?? 0,
            sessionNumber: dto.SessionNumber ?? 0,
            lastEvent: CanadaParliamentDate.parse(dto.LatestBillEventDateTime)
        )
    }
}

// MARK: - Wire format (ourcommons.ca XML)

/// Parses the `<ArrayOfMemberOfParliament>` roster export into `CanadaMember`s.
private final class CanadaMemberParser: NSObject, XMLParserDelegate {
    static func parse(_ data: Data) -> [CanadaMember] {
        let parser = CanadaMemberParser()
        let xml = XMLParser(data: data)
        xml.delegate = parser
        xml.parse()
        return parser.members
    }

    private var members: [CanadaMember] = []
    private var text = ""

    private var personID = ""
    private var firstName = ""
    private var lastName = ""
    private var constituency = ""
    private var province = ""
    private var caucus = ""
    private var fromDate = ""

    private override init() {}

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        text = ""
        if elementName == "MemberOfParliament" {
            personID = ""; firstName = ""; lastName = ""
            constituency = ""; province = ""; caucus = ""; fromDate = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "PersonId": personID = trimmed
        case "PersonOfficialFirstName": firstName = trimmed
        case "PersonOfficialLastName": lastName = trimmed
        case "ConstituencyName": constituency = trimmed
        case "ConstituencyProvinceTerritoryName": province = trimmed
        case "CaucusShortName": caucus = trimmed
        case "FromDateTime": fromDate = trimmed
        case "MemberOfParliament":
            let name = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { break }
            members.append(CanadaMember(
                name: name,
                party: caucus.isEmpty ? "Independent" : caucus,
                chamber: .commons,
                constituency: constituency.isEmpty ? nil : constituency,
                province: province.isEmpty ? nil : province,
                membershipStart: CanadaParliamentDate.parse(fromDate),
                parliamentID: Int(personID) ?? 0
            ))
        default: break
        }
        text = ""
    }
}

/// A parsed row of the `<ArrayOfVote>` division-list export.
struct CanadaVoteListParser {
    struct Summary {
        let number: Int
        let parliamentNumber: Int
        let sessionNumber: Int
        let subject: String
        let result: String?
        let date: Date?
        let yeas: Int
        let nays: Int
        let paired: Int
        let relatedBillNumber: String?
    }

    static func parse(_ data: Data) -> [Summary] {
        let delegate = Delegate()
        let xml = XMLParser(data: data)
        xml.delegate = delegate
        xml.parse()
        return delegate.votes
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var votes: [Summary] = []
        private var text = ""

        private var number = ""
        private var parliament = ""
        private var session = ""
        private var subject = ""
        private var result = ""
        private var dateText = ""
        private var yeas = ""
        private var nays = ""
        private var paired = ""
        private var billNumber = ""

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String]
        ) {
            text = ""
            if elementName == "Vote" {
                number = ""; parliament = ""; session = ""; subject = ""
                result = ""; dateText = ""; yeas = ""; nays = ""; paired = ""; billNumber = ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            text += string
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch elementName {
            case "DecisionDivisionNumber": number = trimmed
            case "ParliamentNumber": parliament = trimmed
            case "SessionNumber": session = trimmed
            case "DecisionDivisionSubject": subject = trimmed
            case "DecisionResultName": result = trimmed
            case "DecisionEventDateTime": dateText = trimmed
            case "DecisionDivisionNumberOfYeas": yeas = trimmed
            case "DecisionDivisionNumberOfNays": nays = trimmed
            case "DecisionDivisionNumberOfPaired": paired = trimmed
            case "BillNumberCode": billNumber = trimmed
            case "Vote":
                guard let n = Int(number) else { break }
                votes.append(Summary(
                    number: n,
                    parliamentNumber: Int(parliament) ?? 0,
                    sessionNumber: Int(session) ?? 0,
                    subject: subject.isEmpty ? "Division \(n)" : subject,
                    result: result.isEmpty ? nil : result,
                    date: CanadaParliamentDate.parse(dateText),
                    yeas: Int(yeas) ?? 0,
                    nays: Int(nays) ?? 0,
                    paired: Int(paired) ?? 0,
                    relatedBillNumber: billNumber.isEmpty ? nil : billNumber
                ))
            default: break
            }
            text = ""
        }
    }
}

/// Parses the `<ArrayOfVoteParticipant>` per-division export into member votes.
private final class CanadaVoteDetailParser: NSObject, XMLParserDelegate {
    static func parse(_ data: Data) -> [CanadaMemberVote] {
        let parser = CanadaVoteDetailParser()
        let xml = XMLParser(data: data)
        xml.delegate = parser
        xml.parse()
        return parser.memberVotes
    }

    private var memberVotes: [CanadaMemberVote] = []
    private var text = ""

    private var personID = ""
    private var firstName = ""
    private var lastName = ""
    private var caucus = ""
    private var constituency = ""
    private var voteValue = ""

    private override init() {}

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        text = ""
        if elementName == "VoteParticipant" {
            personID = ""; firstName = ""; lastName = ""
            caucus = ""; constituency = ""; voteValue = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "PersonId": personID = trimmed
        case "PersonOfficialFirstName": firstName = trimmed
        case "PersonOfficialLastName": lastName = trimmed
        case "CaucusShortName": caucus = trimmed
        case "ConstituencyName": constituency = trimmed
        case "VoteValueName": voteValue = trimmed
        case "VoteParticipant":
            let name = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { break }
            memberVotes.append(CanadaMemberVote(
                id: personID.isEmpty ? name : personID,
                name: name,
                party: caucus.isEmpty ? "Independent" : caucus,
                constituency: constituency.isEmpty ? nil : constituency,
                position: CanadaVotePosition(name: voteValue)
            ))
        default: break
        }
        text = ""
    }
}
