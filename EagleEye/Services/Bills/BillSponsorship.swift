//
//  BillSponsorship.swift
//  EagleEye
//
//  Who is behind a bill: its sponsor, its cosponsors (with their party split,
//  a quick read on how bipartisan the bill is), and the official places to read
//  more — the bill's Congress.gov page and any CBO cost estimate. Loaded on
//  demand from the bill's detail and cosponsors endpoints.
//

import Foundation

/// A member who sponsored or cosponsored a bill.
struct BillBacker: Identifiable, Hashable, Codable {
    let bioguideID: String
    /// "First Last", rebuilt from the name parts — Congress.gov's own
    /// `fullName` is a roster string like "Rep. Panetta, Jimmy [D-CA-19]".
    let name: String
    let party: Party
    /// Two-letter postal code.
    let state: String
    let district: Int?
    /// True when they signed on the day the bill was introduced.
    let isOriginalCosponsor: Bool

    var id: String { bioguideID }

    /// e.g. "D-CA-19" or "R-TX".
    var tag: String {
        let base = "\(party.abbreviation)-\(state)"
        return district.map { "\(base)-\($0)" } ?? base
    }
}

struct BillSponsorship: Hashable, Codable {
    let sponsors: [BillBacker]
    let cosponsors: [BillBacker]
    /// Congress.gov's own count, which can exceed `cosponsors.count` if the
    /// list request was capped.
    let cosponsorCount: Int
    let introducedDate: Date?
    /// The bill's public Congress.gov page.
    let congressGovURL: URL?
    /// The most recent Congressional Budget Office cost estimate, if any.
    let costEstimateURL: URL?

    func cosponsorCount(of party: Party) -> Int {
        cosponsors.filter { $0.party == party }.count
    }

    /// Whether both major parties are behind the bill (sponsor included). An
    /// independent alongside one party doesn't count: a Democratic bill that
    /// Sanders or King cosponsors isn't what "bipartisan" means.
    var isBipartisan: Bool {
        let parties = Set((sponsors + cosponsors).map(\.party))
        return parties.contains(.democrat) && parties.contains(.republican)
    }

    /// How `bioguideID` relates to the bill, for calling out the user's own
    /// representatives.
    enum Role: Equatable { case sponsor, cosponsor }

    func role(ofBioguideID bioguideID: String) -> Role? {
        if sponsors.contains(where: { $0.bioguideID == bioguideID }) { return .sponsor }
        if cosponsors.contains(where: { $0.bioguideID == bioguideID }) { return .cosponsor }
        return nil
    }
}

// MARK: - Wire format

struct BillSponsorshipDetailResponse: Decodable {
    let bill: BillPayload

    struct BillPayload: Decodable {
        let sponsors: [BackerDTO]?
        let cosponsors: CosponsorSummary?
        let introducedDate: String?
        let legislationUrl: String?
        let cboCostEstimates: [CostEstimate]?
    }

    struct CosponsorSummary: Decodable {
        let count: Int?
    }

    struct CostEstimate: Decodable {
        let pubDate: String?
        let url: String?
    }
}

struct BillCosponsorsResponse: Decodable {
    let cosponsors: [BackerDTO]
}

struct BackerDTO: Decodable {
    let bioguideId: String?
    let firstName: String?
    let lastName: String?
    let fullName: String?
    let party: String?
    let state: String?
    let district: Int?
    let isOriginalCosponsor: Bool?
    /// Present on a cosponsor who later took their name off the bill.
    let sponsorshipWithdrawnDate: String?
}

extension BillBacker {
    /// `nil` for an entry with no Bioguide ID, or one that withdrew.
    init?(dto: BackerDTO) {
        guard let bioguideID = dto.bioguideId, !bioguideID.isEmpty,
              dto.sponsorshipWithdrawnDate == nil else { return nil }
        let parts = [dto.firstName, dto.lastName].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let name = parts.isEmpty ? (dto.fullName ?? bioguideID) : parts.joined(separator: " ")
        self.init(
            bioguideID: bioguideID,
            name: name,
            party: CongressService.party(fromCode: dto.party),
            state: dto.state ?? "",
            district: dto.district,
            isOriginalCosponsor: dto.isOriginalCosponsor ?? false
        )
    }
}

extension BillSponsorship {
    static func make(detail: BillSponsorshipDetailResponse.BillPayload, cosponsors: [BackerDTO]) -> BillSponsorship {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        let backers = cosponsors.compactMap(BillBacker.init(dto:))
        // Newest estimate first; ISO-8601 strings sort chronologically.
        let estimate = (detail.cboCostEstimates ?? [])
            .sorted { ($0.pubDate ?? "") > ($1.pubDate ?? "") }
            .first?.url

        return BillSponsorship(
            sponsors: (detail.sponsors ?? []).compactMap(BillBacker.init(dto:)),
            cosponsors: backers.sorted { $0.name < $1.name },
            cosponsorCount: max(detail.cosponsors?.count ?? 0, backers.count),
            introducedDate: detail.introducedDate.flatMap(formatter.date(from:)),
            congressGovURL: detail.legislationUrl.flatMap(URL.init(string:)),
            costEstimateURL: estimate.flatMap(URL.init(string:))
        )
    }
}

extension CongressService {
    /// The bill's sponsor, cosponsors and official links, or `nil` when the
    /// bill's detail couldn't be loaded. A failed cosponsor list degrades to
    /// the count alone rather than failing the whole lookup.
    func billSponsorship(congress: Int, type: String, number: String) async -> BillSponsorship? {
        let path = "bill/\(congress)/\(type.lowercased())/\(number)"
        async let detailRequest = try? getJSON(BillSponsorshipDetailResponse.self, path: path)
        async let cosponsorRequest = try? getJSON(
            BillCosponsorsResponse.self,
            path: "\(path)/cosponsors",
            queryItems: [URLQueryItem(name: "limit", value: "250")]
        )
        guard let detail = await detailRequest else { return nil }
        return BillSponsorship.make(detail: detail.bill, cosponsors: await cosponsorRequest?.cosponsors ?? [])
    }
}
