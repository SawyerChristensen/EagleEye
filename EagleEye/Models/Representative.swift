//
//  Representative.swift
//  EagleEye
//
//  A member of Congress representing the user.
//

import Foundation
import CoreLocation
import SwiftUI

/// A political party affiliation.
enum Party: String, Codable {
    case democrat = "Democrat"
    case republican = "Republican"
    case independent = "Independent"

    /// Single-letter abbreviation, e.g. "D", "R", "I".
    var abbreviation: String { String(rawValue.prefix(1)) }

    /// The color used to represent this party throughout the app, e.g. the
    /// district map fill and the profile's party-colored accents.
    var color: Color {
        switch self {
        case .democrat: .blue
        case .republican: .red
        case .independent: .purple
        }
    }
}

/// The office a member of Congress holds.
enum Office: String, Codable {
    case senator = "Senator"
    case representative = "Representative"
}

/// How a member voted on a particular bill.
enum VotePosition: String, Codable {
    case yea = "Yea"
    case nay = "Nay"
    case present = "Present"
    case notVoting = "Did Not Vote"

    /// The position for display. `rawValue` is the persisted English value;
    /// shown directly it stays English in every locale. Keyed dynamically, so
    /// the four values are hand-added to the String Catalog (and pinned there
    /// by `DynamicLocalizationKeyTests`).
    var localizedName: String {
        String(localized: String.LocalizationValue(rawValue))
    }
}

/// Why a member's recent votes couldn't be loaded. Senators' votes come from
/// Senate.gov, whose CDN turns away some networks outright (see
/// `SenateService`), so an empty record can mean "couldn't ask" as easily as
/// "hasn't voted" — this keeps the two apart.
enum VoteLoadFailure: String, Codable, Hashable, Sendable, Error {
    /// The source answered but refused the request (HTTP 401, 403 or 429).
    case refused
    /// The source couldn't be reached, or answered with something unreadable.
    case unreachable

    /// The more telling of several failures: a refusal names its cause, so it
    /// wins over a generic "couldn't reach". `nil` for no failures.
    static func combined(_ failures: some Sequence<VoteLoadFailure>) -> VoteLoadFailure? {
        var result: VoteLoadFailure?
        for failure in failures {
            if failure == .refused { return .refused }
            result = failure
        }
        return result
    }
}

/// A single recorded vote, used on the member's profile.
struct VoteRecord: Codable, Hashable {
    /// Display name of the legislation voted on, e.g.
    /// "Clean Energy Innovation Act — H.R. 1842".
    let billTitle: String
    let position: VotePosition
    let date: Date
    /// The specific floor question, e.g. "On Passage" — surfaced when a vote is
    /// tapped for detail. `nil` for placeholder sample data.
    let question: String?
    /// Identifiers for the measure voted on, used to open its detail screen from
    /// the voting-history tab. `nil` for placeholder sample data.
    let congress: Int?
    let type: String?
    let number: String?

    init(
        billTitle: String,
        position: VotePosition,
        date: Date,
        question: String? = nil,
        congress: Int? = nil,
        type: String? = nil,
        number: String? = nil
    ) {
        self.billTitle = billTitle
        self.position = position
        self.date = date
        self.question = question
        self.congress = congress
        self.type = type
        self.number = number
    }

    /// A navigable reference to the measure voted on, so a vote row can open the
    /// same bill-detail screen the home feed does. `nil` when the identifiers
    /// needed to load the bill aren't available.
    var legislationRef: LegislationRef? {
        guard let congress, let type, !type.isEmpty,
              let number, !number.isEmpty else { return nil }
        return LegislationRef(congress: congress, type: type, number: number, title: billTitle)
    }
}

/// A reference to a piece of legislation a member sponsored or cosponsored.
/// Carries the identifiers needed to open the bill's detail screen, not just a
/// display string, so each row in the profile can navigate to the full bill.
struct LegislationRef: Codable, Hashable, Identifiable {
    let id: UUID
    /// The Congress the measure belongs to, e.g. 119.
    let congress: Int?
    /// The measure type code, e.g. "HR", "S", "HRES".
    let type: String?
    /// The measure number as a string, e.g. "1842".
    let number: String?
    /// The official title, without the "— H.R. 1234" suffix.
    let title: String

    /// The familiar short name shown in the UI, e.g. "Clean Water Act — H.R. 1234".
    var displayTitle: String {
        Bill.displayTitle(type: type, number: number, title: title)
    }

    /// Whether enough identifiers are present to load the bill's detail screen.
    /// Sample data carries only a title, so those rows render without a chevron.
    var isNavigable: Bool {
        congress != nil && type?.isEmpty == false && number?.isEmpty == false
    }

    init(id: UUID = UUID(), congress: Int? = nil, type: String? = nil, number: String? = nil, title: String) {
        self.id = id
        self.congress = congress
        self.type = type
        self.number = number
        self.title = title
    }
}

/// A link to a member's presence on a social-media platform.
struct SocialLink: Codable, Hashable, Identifiable {
    enum Platform: String, Codable, CaseIterable {
        case twitter, facebook, youtube, instagram

        /// Human-readable name, e.g. "X" for the platform formerly Twitter.
        var displayName: String {
            switch self {
            case .twitter: "X"
            case .facebook: "Facebook"
            case .youtube: "YouTube"
            case .instagram: "Instagram"
            }
        }

        /// Name of the monochrome brand-logo asset (template-rendered) shown
        /// beside the platform name.
        var iconName: String {
            switch self {
            case .twitter: "LogoX"
            case .facebook: "LogoFacebook"
            case .youtube: "LogoYouTube"
            case .instagram: "LogoInstagram"
            }
        }
    }

    let platform: Platform
    /// The account handle or ID, without a leading "@".
    let handle: String

    var id: String { platform.rawValue }

    /// The public profile URL for this account.
    var url: URL? {
        switch platform {
        case .twitter: URL(string: "https://x.com/\(handle)")
        case .facebook: URL(string: "https://facebook.com/\(handle)")
        case .youtube: URL(string: "https://youtube.com/\(handle)")
        case .instagram: URL(string: "https://instagram.com/\(handle)")
        }
    }
}

/// Office contact details for a member, shown on the profile.
struct ContactInfo: Codable, Hashable {
    /// The Washington, D.C. office address, as one display string.
    let officeAddress: String?
    /// The office telephone number.
    let phone: String?
    /// The member's official government website.
    let website: URL?
    /// Links to the member's social-media accounts.
    let socialLinks: [SocialLink]

    init(
        officeAddress: String? = nil,
        phone: String? = nil,
        website: URL? = nil,
        socialLinks: [SocialLink] = []
    ) {
        self.officeAddress = officeAddress
        self.phone = phone
        self.website = website
        self.socialLinks = socialLinks
    }

    /// Whether there's anything worth showing in the contact section.
    var hasContent: Bool {
        officeAddress?.isEmpty == false || phone?.isEmpty == false
            || website != nil || !socialLinks.isEmpty
    }
}

/// A summary of a member's stock-trade disclosures under the STOCK Act, shown
/// on the profile. Built from the House Clerk's Periodic Transaction Report
/// (PTR) index for representatives, or the Senate eFD search for senators.
struct TradingActivity: Codable, Hashable {
    /// Number of Periodic Transaction Reports filed in the trailing window.
    let recentReportCount: Int
    /// Date of the most recent Periodic Transaction Report, if any.
    let latestReportDate: Date?
    /// A link to view the member's disclosures — the most recent filing itself,
    /// or a generic search portal if that couldn't be resolved.
    let disclosureURL: URL?
    /// Whether this reflects the member's real filed reports rather than just a
    /// pointer to where their filings live (e.g. the disclosure source was
    /// unreachable).
    let isCovered: Bool

    init(
        recentReportCount: Int = 0,
        latestReportDate: Date? = nil,
        disclosureURL: URL? = nil,
        isCovered: Bool = false
    ) {
        self.recentReportCount = recentReportCount
        self.latestReportDate = latestReportDate
        self.disclosureURL = disclosureURL
        self.isCovered = isCovered
    }
}

/// An estimate of how a member's disclosed stock portfolio performed over a
/// calendar year, measured against the S&P 500 for that same year — the basis
/// for the profile's "Beats the Market" indicator. Sourced once a year from
/// Unusual Whales' published year-end congressional-trading report, so only
/// members whose figures that report lists carry one.
struct MarketPerformance: Codable, Hashable {
    /// Where a figure came from: the hand-curated Unusual Whales year-end
    /// snapshot, or an in-app estimate computed from the member's own PTR
    /// filings. Surfaced in the UI so the reader knows which they're seeing.
    enum Source: String, Codable, Hashable {
        case curatedSnapshot
        case computedEstimate
    }

    /// The calendar year the figures cover, e.g. 2025.
    let year: Int
    /// The member's estimated total portfolio return for the year, in percent.
    let returnPercent: Double
    /// The S&P 500's return for the same year, in percent, as published in the
    /// source report (the figure the member's return is ranked against).
    let benchmarkPercent: Double
    /// Where the figure was published, for a "read the report" link.
    let sourceURL: URL?
    /// Whether this is the curated snapshot figure or an in-app estimate.
    let source: Source

    /// Whether the member's portfolio outperformed the S&P 500 that year.
    var beatsMarket: Bool { returnPercent > benchmarkPercent }

    /// Percentage points above (positive) or below (negative) the benchmark.
    var marginPercent: Double { returnPercent - benchmarkPercent }

    init(year: Int, returnPercent: Double, benchmarkPercent: Double, sourceURL: URL?, source: Source) {
        self.year = year
        self.returnPercent = returnPercent
        self.benchmarkPercent = benchmarkPercent
        self.sourceURL = sourceURL
        self.source = source
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        year = try container.decode(Int.self, forKey: .year)
        returnPercent = try container.decode(Double.self, forKey: .returnPercent)
        benchmarkPercent = try container.decode(Double.self, forKey: .benchmarkPercent)
        sourceURL = try container.decodeIfPresent(URL.self, forKey: .sourceURL)
        // Delegation caches written before `source` existed only ever held
        // curated snapshot figures, so that's the safe fallback.
        source = try container.decodeIfPresent(Source.self, forKey: .source) ?? .curatedSnapshot
    }
}

/// A source of campaign funding, used on the member's profile.
struct Funder: Codable, Hashable {
    let name: String
    /// Total contributions in whole dollars.
    let amount: Int
    /// Broad industry or interest category, e.g. "Technology".
    let category: String
}

/// A congressional representative the user can follow and track.
struct Representative: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let party: Party
    let office: Office
    let state: String
    /// District number for House members; `nil` for senators.
    let district: Int?
    /// Congress.gov Bioguide identifier (e.g. "P000197"); `nil` for sample data.
    let bioguideID: String?
    /// Approximate location of the member's district office, used on the map.
    let officeLatitude: Double
    let officeLongitude: Double

    // MARK: - Profile

    /// Official portrait image. When `nil`, the UI falls back to initials.
    let portraitURL: URL?
    /// The date the member first took office, used to compute tenure.
    let tenureStart: Date
    /// Congressional committees the member sits on.
    let committees: [String]
    /// The member's recent significant floor votes, newest first.
    let keyVotes: [VoteRecord]
    /// Why the last refresh couldn't load `keyVotes`; `nil` when it could. Set
    /// alongside whatever votes are still on hand — none, or the ones loaded
    /// on an earlier refresh — so "couldn't load" never reads as "hasn't voted".
    let voteLoadFailure: VoteLoadFailure?
    /// Bills the member sponsored.
    let sponsoredBills: [LegislationRef]
    /// Bills the member cosponsored.
    let cosponsoredBills: [LegislationRef]
    /// Top campaign funders — the organizations whose PACs gave most directly.
    let funders: [Funder]
    /// Top individual contributors, grouped by employer (labeled "Employees")
    /// or, for the self-employed and independents, by occupation.
    let individualFunders: [Funder]
    /// Office address, phone, website, and social links; `nil` until loaded.
    let contact: ContactInfo?
    /// Stock-trade disclosure summary; `nil` until loaded.
    let tradingActivity: TradingActivity?
    /// Estimated annual trading performance vs. the market; `nil` unless the
    /// member appears in the bundled year-end trading report.
    let marketPerformance: MarketPerformance?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: officeLatitude, longitude: officeLongitude)
    }

    /// Whether the office coordinate has been geocoded, as opposed to still
    /// sitting at the (0, 0) default — off the coast of Africa, not useful on
    /// a map.
    var hasResolvedCoordinate: Bool {
        officeLatitude != 0 || officeLongitude != 0
    }

    /// Returns a copy with the sponsored and cosponsored bill lists replaced,
    /// used to fill in those profile sections after the member's legislation is
    /// loaded from Congress.gov.
    func withBills(sponsored: [LegislationRef], cosponsored: [LegislationRef]) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: officeLatitude,
            officeLongitude: officeLongitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: voteLoadFailure,
            sponsoredBills: sponsored,
            cosponsoredBills: cosponsored,
            funders: funders,
            individualFunders: individualFunders,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// Returns a copy with the voting history replaced, used to fill in that
    /// profile section after the member's recent floor votes are loaded.
    /// `failure` says why they couldn't be, when they couldn't.
    func withVotes(_ keyVotes: [VoteRecord], failure: VoteLoadFailure? = nil) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: officeLatitude,
            officeLongitude: officeLongitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: failure,
            sponsoredBills: sponsoredBills,
            cosponsoredBills: cosponsoredBills,
            funders: funders,
            individualFunders: individualFunders,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// Returns a copy with the committee list replaced, used to fill in that
    /// profile section after the member's assignments are loaded.
    func withCommittees(_ committees: [String]) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: officeLatitude,
            officeLongitude: officeLongitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: voteLoadFailure,
            sponsoredBills: sponsoredBills,
            cosponsoredBills: cosponsoredBills,
            funders: funders,
            individualFunders: individualFunders,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// Returns a copy with the PAC and individual funder lists replaced, used to
    /// fill in those profile sections after the member's campaign finance data is
    /// loaded from OpenFEC.
    func withFunders(pac: [Funder], individual: [Funder]) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: officeLatitude,
            officeLongitude: officeLongitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: voteLoadFailure,
            sponsoredBills: sponsoredBills,
            cosponsoredBills: cosponsoredBills,
            funders: pac,
            individualFunders: individual,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// Returns a copy with the stock-trade disclosure summary filled in, used
    /// after the member's Periodic Transaction Reports are loaded.
    func withTradingActivity(_ tradingActivity: TradingActivity) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: officeLatitude,
            officeLongitude: officeLongitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: voteLoadFailure,
            sponsoredBills: sponsoredBills,
            cosponsoredBills: cosponsoredBills,
            funders: funders,
            individualFunders: individualFunders,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// Returns a copy with the contact information filled in, used after the
    /// member's office details and social links are loaded.
    func withContact(_ contact: ContactInfo) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: officeLatitude,
            officeLongitude: officeLongitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: voteLoadFailure,
            sponsoredBills: sponsoredBills,
            cosponsoredBills: cosponsoredBills,
            funders: funders,
            individualFunders: individualFunders,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// Returns a copy with the office coordinate filled in, used after the
    /// member's Washington office address is geocoded for the map tab.
    func withCoordinate(latitude: Double, longitude: Double) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: latitude,
            officeLongitude: longitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: voteLoadFailure,
            sponsoredBills: sponsoredBills,
            cosponsoredBills: cosponsoredBills,
            funders: funders,
            individualFunders: individualFunders,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// Returns a copy with the annual trading-performance estimate filled in,
    /// used after the member is matched against the bundled year-end report.
    func withMarketPerformance(_ marketPerformance: MarketPerformance) -> Representative {
        Representative(
            id: id,
            name: name,
            party: party,
            office: office,
            state: state,
            district: district,
            bioguideID: bioguideID,
            officeLatitude: officeLatitude,
            officeLongitude: officeLongitude,
            portraitURL: portraitURL,
            tenureStart: tenureStart,
            committees: committees,
            keyVotes: keyVotes,
            voteLoadFailure: voteLoadFailure,
            sponsoredBills: sponsoredBills,
            cosponsoredBills: cosponsoredBills,
            funders: funders,
            individualFunders: individualFunders,
            contact: contact,
            tradingActivity: tradingActivity,
            marketPerformance: marketPerformance
        )
    }

    /// A short subtitle like "Senator · California (D)". A non-voting delegate
    /// or resident commissioner is named as such rather than as "Rep." — see
    /// `isNonVotingDelegate`.
    var subtitle: String {
        switch office {
        case .senator:
            "Senator · \(state) (\(party.abbreviation))"
        case .representative:
            isNonVotingDelegate
                ? "\(officeTitle) · \(state) (\(party.abbreviation))"
                : "Rep. · \(state)\(district.map { "-\($0)" } ?? "") (\(party.abbreviation))"
        }
    }

    /// Office and party only, e.g. "Senator, Democrat" or "Delegate, Democrat".
    var roleDescription: String {
        "\(officeTitle), \(party.rawValue)"
    }

    /// A human-readable tenure length, e.g. "In office 8 years".
    var tenureDescription: String {
        let years = Calendar.current.dateComponents([.year], from: tenureStart, to: Date()).year ?? 0
        if years < 1 {
            return "In office less than a year"
        }
        return "In office \(years) year\(years == 1 ? "" : "s")"
    }

    init(
        id: UUID = UUID(),
        name: String,
        party: Party,
        office: Office,
        state: String,
        district: Int? = nil,
        bioguideID: String? = nil,
        officeLatitude: Double,
        officeLongitude: Double,
        portraitURL: URL? = nil,
        tenureStart: Date = Date(),
        committees: [String] = [],
        keyVotes: [VoteRecord] = [],
        voteLoadFailure: VoteLoadFailure? = nil,
        sponsoredBills: [LegislationRef] = [],
        cosponsoredBills: [LegislationRef] = [],
        funders: [Funder] = [],
        individualFunders: [Funder] = [],
        contact: ContactInfo? = nil,
        tradingActivity: TradingActivity? = nil,
        marketPerformance: MarketPerformance? = nil
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.office = office
        self.state = state
        self.district = district
        self.bioguideID = bioguideID
        self.officeLatitude = officeLatitude
        self.officeLongitude = officeLongitude
        self.portraitURL = portraitURL
        self.tenureStart = tenureStart
        self.committees = committees
        self.keyVotes = keyVotes
        self.voteLoadFailure = voteLoadFailure
        self.sponsoredBills = sponsoredBills
        self.cosponsoredBills = cosponsoredBills
        self.funders = funders
        self.individualFunders = individualFunders
        self.contact = contact
        self.tradingActivity = tradingActivity
        self.marketPerformance = marketPerformance
    }
}

// MARK: - Non-voting delegates
//
// Washington, D.C., Puerto Rico, and the four permanently-inhabited territories
// (Guam, the U.S. Virgin Islands, American Samoa, the Northern Mariana Islands)
// each send one member to the U.S. House: five "Delegates" and, for Puerto Rico,
// a "Resident Commissioner". They are sworn in, sit on and vote in committee,
// and sponsor legislation, but under House rules they cannot vote on final
// passage on the floor.
//
// Congress.gov returns them on the `/member` roster exactly like an at-large
// House member — chamber "House of Representatives", no district number — so
// `Representative.init(member:)` maps them to `.representative` with a `nil`
// district and `RepresentativesStore.delegation(from:district:)` seats them as
// the user's sole House member (the lowest-district fallback catches them, since
// no numbered district resolves for their seat). On the district map only D.C.
// and Puerto Rico appear, as district `0`; the four territories have no bundled
// boundary. This is deliberate: the app *seats* these members because they are
// the only House representation their constituents have. `isNonVotingDelegate`
// lets the UI and the roster tests tell them apart from a voting member.
// See `docs/NonVotingMembers.md`.

extension Representative {
    /// Two-letter codes for the six jurisdictions represented in the House by a
    /// non-voting delegate or resident commissioner rather than a voting member.
    static let nonVotingDelegateJurisdictionCodes: Set<String> = ["DC", "PR", "GU", "VI", "AS", "MP"]

    /// The full names Congress.gov returns for those six, keyed by code. Held
    /// here as literals — rather than reusing `MapBoundary.stateName(for:)` —
    /// because `Representative` is also compiled into the widget extension,
    /// which does not include the map-boundary code. `NonVotingMemberTests`
    /// pins these against `MapBoundary` so the two never drift.
    static let nonVotingDelegateJurisdictionNamesByCode: [String: String] = [
        "DC": "District of Columbia",
        "PR": "Puerto Rico",
        "GU": "Guam",
        "VI": "U.S. Virgin Islands",
        "AS": "American Samoa",
        "MP": "Northern Mariana Islands",
    ]

    private static let nonVotingDelegateJurisdictionNames: Set<String> =
        Set(nonVotingDelegateJurisdictionNamesByCode.values)

    private static let nonVotingDelegateCodesByName: [String: String] = Dictionary(
        uniqueKeysWithValues: nonVotingDelegateJurisdictionNamesByCode.map { ($0.value, $0.key) }
    )

    /// Whether this member is a non-voting House delegate or — for Puerto Rico —
    /// the resident commissioner: seated and shown by the app, but without a
    /// vote on final passage on the House floor.
    var isNonVotingDelegate: Bool {
        guard office == .representative else { return false }
        return Representative.nonVotingDelegateJurisdictionCodes.contains(state.uppercased())
            || Representative.nonVotingDelegateJurisdictionNames.contains(state)
    }

    /// The formal title of the seat this member holds: "Senator",
    /// "Representative", "Delegate", or — for Puerto Rico — "Resident
    /// Commissioner".
    var officeTitle: String {
        guard isNonVotingDelegate else { return office.rawValue }
        return Representative.jurisdictionCode(for: state) == "PR" ? "Resident Commissioner" : "Delegate"
    }

    /// Two-letter code for a `state` value that may already be a code or one of
    /// the six non-voting jurisdictions' full names.
    static func jurisdictionCode(for state: String) -> String {
        if state.count == 2 { return state.uppercased() }
        return nonVotingDelegateCodesByName[state] ?? state
    }
}

// MARK: - Deep linking & sharing

extension Representative {
    /// The `eagleeye://representative?bioguide=…` URL that reopens the app
    /// straight to this member's profile (parsed by `AppDeepLink`). Used by the
    /// detail screen's share sheet. `nil` for members with no Bioguide ID to
    /// look back up (e.g. sample data or a Senate roll-call roster row).
    var deepLinkURL: URL? {
        guard let bioguideID, !bioguideID.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "eagleeye"
        components.host = "representative"
        components.queryItems = [URLQueryItem(name: "bioguide", value: bioguideID)]
        return components.url
    }
}
