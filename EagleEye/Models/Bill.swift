//
//  Bill.swift
//  EagleEye
//
//  A piece of legislation moving through Congress.
//

import Foundation

/// The chamber a bill originates in.
enum Chamber: String, Codable {
    case house = "House"
    case senate = "Senate"

    var symbolName: String {
        switch self {
        case .house: "building.columns"
        case .senate: "building.columns.fill"
        }
    }

    /// The chamber's name for display. `rawValue` stays English — it's what is
    /// persisted and compared — so never show it directly.
    var localizedName: String {
        switch self {
        case .house: String(localized: "House", comment: "The U.S. House of Representatives, as a short chamber name.")
        case .senate: String(localized: "Senate", comment: "The U.S. Senate, as a short chamber name.")
        }
    }

    /// "House Vote" / "Senate Vote" — the heading over a chamber's roll call.
    var voteHeading: String {
        switch self {
        case .house: String(localized: "House Vote", comment: "Heading over the House roll-call tally on a bill.")
        case .senate: String(localized: "Senate Vote", comment: "Heading over the Senate roll-call tally on a bill.")
        }
    }

    /// "Failed in House" / "Failed in Senate" — a bill defeated on this
    /// chamber's floor. Whole phrases per chamber, since the preposition and
    /// article change with the noun in most of the shipped languages.
    var failedLabel: String {
        switch self {
        case .house: String(localized: "Failed in House", comment: "Status pill for a bill defeated on the House floor.")
        case .senate: String(localized: "Failed in Senate", comment: "Status pill for a bill defeated on the Senate floor.")
        }
    }
}

/// Where a bill currently sits in the legislative process.
enum BillStatus: String, Codable, CaseIterable {
    case introduced = "Introduced"
    case inCommittee = "In Committee"
    case passedHouse = "Passed House"
    case passedSenate = "Passed Senate"
    case toPresident = "To President"
    case enacted = "Enacted"

    var tint: String {
        switch self {
        case .introduced, .inCommittee: "secondary"
        case .passedHouse, .passedSenate, .toPresident: "blue"
        case .enacted: "green"
        }
    }

    /// A single label that folds in the chamber where it adds meaning, e.g.
    /// "Introduced to the House". Stages that already name a chamber
    /// ("Passed House") or don't involve one ("Enacted") read on their own.
    ///
    /// Localized, and spelled out per chamber rather than interpolated so each
    /// language can decline the phrase properly. `rawValue` is the persisted
    /// English identifier and must not be shown in its place.
    func displayLabel(chamber: Chamber) -> String {
        switch (self, chamber) {
        case (.introduced, .house):
            String(localized: "Introduced to the House", comment: "Bill status pill.")
        case (.introduced, .senate):
            String(localized: "Introduced to the Senate", comment: "Bill status pill.")
        case (.inCommittee, .house):
            String(localized: "In House Committee", comment: "Bill status pill.")
        case (.inCommittee, .senate):
            String(localized: "In Senate Committee", comment: "Bill status pill.")
        case (.passedHouse, _):
            String(localized: "Passed House", comment: "Bill status pill: the bill cleared the House.")
        case (.passedSenate, _):
            String(localized: "Passed Senate", comment: "Bill status pill: the bill cleared the Senate.")
        case (.toPresident, _):
            String(localized: "To President", comment: "Bill status pill: the bill has been sent to the president.")
        case (.enacted, _):
            String(localized: "Enacted", comment: "Bill status pill: the bill became law.")
        }
    }

    /// The SF Symbol shown on the status pill. Committee stages read as people
    /// (a group in committee, filled once it's the Senate's), "To President"
    /// as the person who acts on it next, and "Enacted" as the signed law
    /// itself; the other stages fall back to the originating chamber's icon.
    func symbolName(chamber: Chamber) -> String {
        switch self {
        case .introduced, .passedHouse, .passedSenate: chamber.symbolName
        case .inCommittee: chamber == .house ? "person.3" : "person.3.fill"
        case .toPresident: "person.fill"
        case .enacted: "scroll"
        }
    }
}

/// The 32 policy areas the Library of Congress assigns to legislation. A bill
/// carries at most one, which we surface as its single topic alongside a
/// best-matching SF Symbol for quick scanning.
enum PolicyArea: String, CaseIterable {
    case agricultureAndFood = "Agriculture and Food"
    case animals = "Animals"
    case armedForces = "Armed Forces and National Security"
    case artsCultureReligion = "Arts, Culture, Religion"
    case civilRights = "Civil Rights and Liberties, Minority Issues"
    case commerce = "Commerce"
    case congress = "Congress"
    case crime = "Crime and Law Enforcement"
    case economics = "Economics and Public Finance"
    case education = "Education"
    case emergencyManagement = "Emergency Management"
    case energy = "Energy"
    case environment = "Environmental Protection"
    case families = "Families"
    case finance = "Finance and Financial Sector"
    case foreignTrade = "Foreign Trade and International Finance"
    case government = "Government Operations and Politics"
    case health = "Health"
    case housing = "Housing and Community Development"
    case immigration = "Immigration"
    case internationalAffairs = "International Affairs"
    case labor = "Labor and Employment"
    case law = "Law"
    case nativeAmericans = "Native Americans"
    case publicLands = "Public Lands and Natural Resources"
    case science = "Science, Technology, Communications"
    case socialSciences = "Social Sciences and History"
    case socialWelfare = "Social Welfare"
    case sports = "Sports and Recreation"
    case taxation = "Taxation"
    case transportation = "Transportation and Public Works"
    case waterResources = "Water Resources Development"

    /// The SF Symbol shown alongside the topic label.
    var symbolName: String {
        switch self {
        case .agricultureAndFood: "fork.knife"
        case .animals: "pawprint"
        case .armedForces: "shield"
        case .artsCultureReligion: "paintpalette"
        case .civilRights: "hand.raised"
        case .commerce: "cart"
        case .congress: "building.columns"
        case .crime: "lock.shield"
        case .economics: "chart.line.uptrend.xyaxis"
        case .education: "graduationcap"
        case .emergencyManagement: "exclamationmark.triangle"
        case .energy: "bolt"
        case .environment: "leaf"
        case .families: "figure.2.and.child.holdinghands"
        case .finance: "banknote"
        case .foreignTrade: "shippingbox"
        case .government: "building.2"
        case .health: "cross.case"
        case .housing: "house"
        case .immigration: "airplane.arrival"
        case .internationalAffairs: "globe"
        case .labor: "briefcase"
        case .law: "book.closed"
        case .nativeAmericans: "person.3"
        case .publicLands: "mountain.2"
        case .science: "antenna.radiowaves.left.and.right"
        case .socialSciences: "book"
        case .socialWelfare: "heart.text.square"
        case .sports: "sportscourt"
        case .taxation: "percent"
        case .transportation: "bus"
        case .waterResources: "drop"
        }
    }

    /// Resolves a raw policy-area string (e.g. from the Congress API) to a known
    /// area, tolerating case differences.
    static func named(_ raw: String) -> PolicyArea? {
        PolicyArea(rawValue: raw)
            ?? allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame }
    }

    /// The display name for a raw topic string. The 32 canonical areas are
    /// keyed in the String Catalog by their English name (added by hand — the
    /// lookup is dynamic, so the compiler never extracts them); anything else
    /// falls through unchanged.
    static func localizedName(for topic: String) -> String {
        guard let area = named(topic) else { return topic }
        return String(localized: String.LocalizationValue(area.rawValue))
    }

    /// The SF Symbol for a raw topic string, falling back to a generic tag icon
    /// for anything outside the 32 canonical areas.
    static func symbolName(for topic: String) -> String {
        named(topic)?.symbolName ?? "tag"
    }
}

/// A single bill shown in the home feed. `title` is the name of the bill and
/// `summary` is the human-readable description displayed underneath it.
struct Bill: Identifiable, Codable, Hashable {
    let id: UUID
    /// The official short name, e.g. "Clean Water Act — H.R. 1234".
    let title: String
    /// A plain-language summary used as the feed description.
    let summary: String
    /// For acronym-named bills (e.g. "KIDS Act"), the full title the acronym
    /// stands for (e.g. "Kids Internet and Digital Safety Act"), surfaced as a
    /// subtitle. `nil` when the bill isn't acronym-named.
    let acronymExpansion: String?
    /// The bill's title just before a "gut and amend" — a floor amendment that
    /// swapped in unrelated substitute text (and usually a new title) while the
    /// bill kept its number. `nil` for bills that haven't been amended this way.
    let previousTitle: String?
    /// The plain-language summary of the bill's content under `previousTitle`,
    /// when CRS had published one. `nil` when there's no `previousTitle`, or no
    /// summary was published before the swap.
    let previousSummary: String?
    let chamber: Chamber
    let status: BillStatus
    /// The date of the most recent action on the bill.
    let latestActionDate: Date
    /// Broad policy areas the bill touches, used for quick scanning.
    let topics: [String]
    /// The chamber where a floor vote defeated the bill, or `nil` if it hasn't
    /// been voted down. A failed bill is a dead end — it advances no further —
    /// but it's surfaced in the feed so users can see when their representatives
    /// voted a measure down. `status` still records the furthest stage the bill
    /// cleared before failing (e.g. "Passed House" for one the Senate rejected).
    let failedChamber: Chamber?

    /// Whether the bill was defeated by a floor vote.
    var failed: Bool { failedChamber != nil }

    // MARK: - Identifiers
    // Carried so the detail screen can fetch the bill's roll-call votes. `nil`
    // for sample data, which has no live counterpart to look up.

    /// The Congress the bill belongs to, e.g. 119.
    let congress: Int?
    /// The measure type code, e.g. "HR", "S", "HRES".
    let billType: String?
    /// The measure number as a string, e.g. "1842".
    let billNumber: String?

    /// A stable identifier for the bill across separate fetches, used to persist
    /// bookmarks and detect status changes between refreshes — unlike `id`,
    /// which is a fresh UUID every time a bill is decoded from the API. `nil`
    /// for sample data, which has no live counterpart.
    var stableKey: String? {
        guard let congress, let billType, let billNumber else { return nil }
        return "\(congress)-\(billType)-\(billNumber)"
    }

    init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        acronymExpansion: String? = nil,
        previousTitle: String? = nil,
        previousSummary: String? = nil,
        chamber: Chamber,
        status: BillStatus,
        latestActionDate: Date,
        topics: [String] = [],
        failedChamber: Chamber? = nil,
        congress: Int? = nil,
        billType: String? = nil,
        billNumber: String? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.acronymExpansion = acronymExpansion
        self.previousTitle = previousTitle
        self.previousSummary = previousSummary
        self.chamber = chamber
        self.status = status
        self.latestActionDate = latestActionDate
        self.topics = topics
        self.failedChamber = failedChamber
        self.congress = congress
        self.billType = billType
        self.billNumber = billNumber
    }
}

// MARK: - Roll-call votes

/// One member's recorded position on a roll-call vote, used to disclose the full
/// tally on a bill's detail screen.
struct MemberVote: Identifiable, Hashable, Codable {
    /// Identifies the member and spots the user's own representatives. For House
    /// votes this is the Bioguide ID; the Senate roster is keyed by LIS ID rather
    /// than Bioguide, so Senate rows use `matchKey` instead.
    let id: String
    let name: String
    let party: Party
    /// Two-letter state postal code, e.g. "CA".
    let state: String
    let position: VotePosition
}

extension MemberVote {
    /// A chamber-agnostic identity key like "CA|PADILLA", used to match a member
    /// when no Bioguide ID is on hand (the Senate roll-call roster carries LIS
    /// IDs, not Bioguide). State is normalized to its two-letter postal code.
    static func matchKey(state: String, lastName: String) -> String {
        let code = SenateService.stateCode(for: state) ?? state.uppercased()
        return "\(code)|\(lastName.uppercased())"
    }

    /// Derives a surname from a "First Last" display name for use with
    /// `matchKey`, so the user's senators can be matched against the roster.
    static func lastName(fromDisplayName name: String) -> String {
        name.split(separator: " ").last.map(String.init) ?? name
    }
}

/// The roll-call breakdown for one chamber's vote on a bill: how every member
/// voted, plus the question asked and when. House rosters come from Congress.gov;
/// Senate rosters from Senate.gov's roll-call XML.
struct BillVoteTally: Hashable, Codable {
    /// Which chamber's vote this tally is, so the detail screen can label it.
    let chamber: Chamber
    /// The floor question, e.g. "On Passage" or "On Motion to Concur…".
    let question: String?
    let date: Date?
    /// The outcome as reported by the clerk, e.g. "Passed" or "Failed".
    let result: String?
    let memberVotes: [MemberVote]

    func count(_ position: VotePosition) -> Int {
        memberVotes.filter { $0.position == position }.count
    }

    var yea: Int { count(.yea) }
    var nay: Int { count(.nay) }
    var present: Int { count(.present) }
    var notVoting: Int { count(.notVoting) }
    var total: Int { memberVotes.count }
}

/// How a bill cleared a chamber when no roll call was taken, parsed from the
/// action text so the detail screen can name the method rather than show a
/// vague "no vote recorded".
enum PassageMethod: Codable {
    case voiceVote
    case unanimousConsent
}

/// The result of looking up a bill's roll-call votes.
enum BillVoteOutcome: Codable {
    /// One or more recorded roll calls with full member rosters — a bill that
    /// cleared both chambers carries a House and a Senate tally, ordered
    /// most-recent first.
    case recorded([BillVoteTally])
    /// The bill cleared the floor without a roll call. `method` names how when
    /// the action text says so, otherwise `nil`.
    case unrecorded(method: PassageMethod?)
    /// No vote was found — the bill is still pre-floor, or the lookup failed.
    case unavailable
    /// The bill has a roll call in `unavailable` whose roster couldn't be
    /// loaded — Senate.gov turns some networks away — so its absence from
    /// `recorded` (whatever did load, possibly nothing) says nothing about
    /// whether that chamber voted.
    case incomplete(recorded: [BillVoteTally], unavailable: Chamber)

    /// The tallies that loaded, complete or not.
    var tallies: [BillVoteTally] {
        switch self {
        case .recorded(let tallies), .incomplete(let tallies, _): tallies
        case .unrecorded, .unavailable: []
        }
    }

    /// What to show and cache in place of a `cached` outcome. A fresh lookup
    /// that couldn't load a chamber's roll call doesn't displace a cached
    /// outcome that holds that chamber's tally: a passing refusal shouldn't
    /// erase a vote seen earlier. Anything else replaces the cache.
    func replacing(_ cached: BillVoteOutcome?) -> BillVoteOutcome {
        guard case .incomplete(_, let missing) = self,
              let cached,
              cached.tallies.contains(where: { $0.chamber == missing }) else {
            return self
        }
        return cached
    }
}

// MARK: - Display formatting

extension Bill {
    /// The measure's short code, e.g. "H.R. 1842", shown only in the navigation
    /// bar on the detail screen. Derived from the type/number identifiers when
    /// available, otherwise parsed out of the title. `nil` when the bill carries
    /// no recognizable code.
    var displayCode: String? {
        if let prefix = Bill.typePrefix(billType),
           let billNumber, !billNumber.isEmpty {
            return "\(prefix) \(billNumber)"
        }
        return title
            .components(separatedBy: " — ")
            .compactMap { Bill.codeToken($0) }
            .first
    }

    /// The bill's name with its measure code stripped off, e.g. "Clean Energy
    /// Innovation Act". Used in the feed and as the detail screen's title so the
    /// exact code only surfaces in the navigation bar.
    var displayName: String {
        let name = title
            .components(separatedBy: " — ")
            .filter { Bill.codeToken($0) == nil }
            .joined(separator: " — ")
        let cleaned = Bill.stripStatutoryClauses(name)
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? title : cleaned
    }

    /// Strips the "pursuant to …" statutory-citation clause that clutters the
    /// titles of directing and authorizing resolutions, e.g. turning
    /// "Directing the President pursuant to section 5(c) of the War Powers
    /// Resolution to remove …" into "Directing the President to remove …".
    ///
    /// The clause runs from "pursuant to" up to the proper-noun that names the
    /// statute — "Act", "Resolution", "Code", etc. Matching is non-greedy so it
    /// stops at the first such name, and the names must be capitalized so a
    /// lowercase verb like "act" won't cut the clause short. Any comma that set
    /// the clause off ("President, pursuant to …,") is consumed with it so the
    /// surrounding words read naturally rather than leaving a dangling comma.
    static func stripStatutoryClauses(_ text: String) -> String {
        let clausePattern =
            #",?\s*[Pp]ursuant to\b.+?\b(?:Act|Resolution|Code|Constitution|Statutes at Large|U\.S\.C\.)\b"#
        let stripped = text.replacingOccurrences(
            of: clausePattern,
            with: " ",
            options: .regularExpression
        )
        // Collapse the runs of whitespace left where clauses were removed.
        let collapsed = stripped.replacingOccurrences(
            of: #"\s{2,}"#,
            with: " ",
            options: .regularExpression
        )
        // Tidy up spaces stranded before punctuation, e.g. "President , to".
        return collapsed.replacingOccurrences(
            of: #"\s+([,.;:])"#,
            with: "$1",
            options: .regularExpression
        )
    }

    /// Returns the trimmed text when it looks like a measure code (e.g. "H.R.
    /// 1842" or "S. 305"), otherwise `nil`.
    private static func codeToken(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let pattern = #"^[A-Z][A-Za-z.]*\.\s*\d+$"#
        return trimmed.range(of: pattern, options: .regularExpression) != nil ? trimmed : nil
    }

    /// Maps a measure type code (e.g. "HR") to its formatted prefix (e.g. "H.R.").
    private static func typePrefix(_ type: String?) -> String? {
        switch type?.uppercased() {
        case "HR": "H.R."
        case "S": "S."
        case "HRES": "H.Res."
        case "SRES": "S.Res."
        case "HJRES": "H.J.Res."
        case "SJRES": "S.J.Res."
        case "HCONRES": "H.Con.Res."
        case "SCONRES": "S.Con.Res."
        default: nil
        }
    }
}

// MARK: - Deep linking & sharing

extension Bill {
    /// The `eagleeye://bill?congress=…&type=…&number=…` URL that opens the app
    /// straight to this bill's detail screen (parsed by `AppDeepLink`). Used by
    /// the top-bill widget's tap target and by the detail screen's share sheet.
    /// `nil` when the bill lacks the identifiers needed to look it back up (e.g.
    /// sample data or the widget's placeholder bill).
    var deepLinkURL: URL? {
        guard let congress, let billType, let billNumber else { return nil }
        var components = URLComponents()
        components.scheme = "eagleeye"
        components.host = "bill"
        components.queryItems = [
            URLQueryItem(name: "congress", value: String(congress)),
            URLQueryItem(name: "type", value: billType),
            URLQueryItem(name: "number", value: billNumber),
        ]
        return components.url
    }

    /// The bill's current standing as one line, e.g. "Passed House" or
    /// "Introduced to the House" — the same label the detail screen shows under
    /// the title, reused as the share sheet's message.
    var shareStatusLine: String { status.displayLabel(chamber: chamber) }
}

// MARK: - Ranking

extension Bill {
    /// How consequential the bill's current standing is, from 0 (just
    /// introduced) to 1 (enacted). This encodes the feed's priority order:
    /// enacted laws lead, then bills defeated *after* clearing a chamber (so a
    /// "no" vote your representative cast on something that nearly became law is
    /// visible), then bills that passed a chamber, then bills defeated on their
    /// own floor, then those still in committee, then the just-introduced. A
    /// defeated bill advances no further, so its weight reflects how far it got
    /// before failing rather than a live stage.
    var progressWeight: Double {
        if failed {
            switch status {
            // Defeated after clearing a chamber — the most consequential loss.
            case .passedHouse, .passedSenate, .toPresident, .enacted: return 0.75
            // Defeated on its origin floor, having only cleared committee.
            case .introduced, .inCommittee: return 0.3
            }
        }
        switch status {
        case .introduced: return 0.05
        case .inCommittee: return 0.15
        case .passedHouse, .passedSenate: return 0.6
        case .toPresident: return 0.9
        case .enacted: return 1.0
        }
    }

    /// How much legislative progress can boost a bill over fresher activity.
    /// Weighted above recency's 0–1 range so how far a bill has advanced is the
    /// dominant signal: consequential, high-stage bills (enacted laws, floor
    /// defeats) lead the feed even against newer committee churn, and low-stakes
    /// committee action sinks unless it's very recent. At 0.9 an enacted bill
    /// stays ahead of brand-new committee activity for roughly three weeks.
    private static let progressInfluence = 0.9

    /// An extra flat boost for laws that actually took effect. Enacted bills
    /// are the most consequential outcome the feed can show — this keeps them
    /// outranking fresh committee churn for noticeably longer than their
    /// `progressWeight` alone would, even though that weight already sits at
    /// the top of the 0–1 scale.
    private static let enactedBonus = 0.2

    /// A ranking score that surfaces consequential legislation first: it rises
    /// with how far the bill has advanced and decays as its most recent action
    /// ages. Progress leads — an enacted law or a floor defeat outranks committee
    /// churn even when the latter is newer — while recency breaks ties within a
    /// stage and lets a long-dormant bill eventually give way to fresh activity.
    func importance(asOf now: Date = Date()) -> Double {
        let days = max(0, now.timeIntervalSince(latestActionDate) / 86_400)
        // Exponential decay with a roughly three-week time constant.
        let recency = exp(-days / 21)
        // Progress leads and recency modulates: weighting progress above recency's
        // 0–1 range keeps high-stage bills on top while still letting genuinely
        // recent action surface and stale bills sink over time.
        let bonus = (status == .enacted && !failed) ? Self.enactedBonus : 0
        return Self.progressInfluence * progressWeight + recency + bonus
    }
}

extension Array where Element == Bill {
    /// Orders bills by importance (legislative progress plus recency), most
    /// important first.
    func rankedByImportance(asOf now: Date = Date()) -> [Bill] {
        sorted { $0.importance(asOf: now) > $1.importance(asOf: now) }
    }
}
