//
//  CongressService+WireFormat.swift
//  EagleEye
//
//  The Congress.gov API wire-format DTOs and the mapping from those DTOs onto
//  the app's `Representative` and `Bill` models, split out of `CongressService`
//  to keep the service file focused on request/response logic. Also holds the
//  shared date formatters and the `APIKeyPool` helper.
//
//  Like `CongressService.swift`, this file is compiled into both the app and
//  the widget extension targets — see the `APIKeyPool` doc comment below.
//

import Foundation

// MARK: - Wire format

struct MemberListResponse: Decodable {
    let members: [MemberDTO]
}

struct MemberDTO: Decodable {
    let bioguideId: String
    let name: String
    let partyName: String?
    let state: String
    let district: Int?
    let depiction: Depiction?
    let terms: Terms?

    struct Depiction: Decodable {
        let imageUrl: String?
        let attribution: String?
    }

    struct Terms: Decodable {
        let item: [Term]
    }

    struct Term: Decodable {
        let chamber: String?
        let startYear: Int?
        let endYear: Int?
    }
}

// MARK: - Mapping
//
// Live-audited 2026-09-04 against the Congress.gov `/member?currentMember=true`
// roster (539 rows) and the `unitedstates/congress-legislators` second source:
// membership, party, state and chamber matched member-for-member. Notes carried
// forward from that pass —
//   • `district` is `nil` for a member with no numbered seat: every senator, the
//     six at-large states, and the six non-voting delegates (Congress.gov omits
//     the field for them; it is not sent as 0).
//   • `depiction.imageUrl` is absent for a just-seated member until their portrait
//     is published; `portraitURL` is then `nil` and the UI shows a placeholder.
//   • The list endpoint's `name` carries no generational suffix for most members
//     (only "King, Angus S., Jr." and "Weber, Randy K. Sr." did), and uses the
//     member's chosen short form ("Thom", "Mike Rogers") — both are source-level.

extension Representative {
    init?(member: MemberDTO) {
        let terms = member.terms?.item ?? []

        let latestTerm = terms.max { ($0.startYear ?? 0) < ($1.startYear ?? 0) }
        let chamber = latestTerm?.chamber
            ?? (member.district == nil ? "Senate" : "House of Representatives")
        let office: Office = chamber.localizedCaseInsensitiveContains("senate")
            ? .senator : .representative

        let party: Party
        switch member.partyName {
        case "Democratic", "Democrat": party = .democrat
        case "Republican": party = .republican
        default: party = .independent
        }

        let tenureStart = terms.compactMap(\.startYear).min()
            .flatMap { Calendar.current.date(from: DateComponents(year: $0, month: 1, day: 1)) }
            ?? Date()

        self.init(
            name: Self.displayName(fromInvertedOrder: member.name),
            party: party,
            office: office,
            state: member.state,
            district: member.district,
            bioguideID: member.bioguideId,
            officeLatitude: 0,
            officeLongitude: 0,
            portraitURL: member.depiction?.imageUrl.flatMap(URL.init(string:)),
            tenureStart: tenureStart
        )
    }

    /// The generational suffixes Congress.gov trails a member name with, either
    /// after a second comma ("Bishop, Sanford D., Jr.") or — less consistently —
    /// space-joined onto the given names ("Weber, Randy K. Sr.").
    private static let generationalSuffixes: Set<String> = ["Jr.", "Sr.", "II", "III", "IV", "V"]

    /// Reorders Congress.gov's "Last, First Middle" member name into
    /// "First Middle Last". A generational suffix is kept trailing the reordered
    /// name ("Sanford D. Bishop, Jr.") rather than being folded into the given
    /// names, which the old first-comma-only split did ("Sanford D., Jr. Bishop").
    /// The suffix may arrive after a second comma ("Bishop, Sanford D., Jr.") or
    /// space-joined onto the given-names segment ("Weber, Randy K. Sr."), which
    /// the comma split alone would reorder to "Randy K. Sr. Weber".
    private static func displayName(fromInvertedOrder name: String) -> String {
        let parts = name
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard parts.count >= 2 else { return name }

        var givenNames = parts[1]
        var suffixes = Array(parts.dropFirst(2))

        if suffixes.isEmpty, let lastSpace = givenNames.lastIndex(of: " ") {
            let trailing = String(givenNames[givenNames.index(after: lastSpace)...])
            if generationalSuffixes.contains(trailing) {
                suffixes = [trailing]
                givenNames = String(givenNames[..<lastSpace])
            }
        }

        let reordered = "\(givenNames) \(parts[0])"
        return suffixes.isEmpty ? reordered : "\(reordered), \(suffixes.joined(separator: ", "))"
    }
}

// MARK: - Member legislation wire format

/// Shared shape for the sponsored- and cosponsored-legislation endpoints, which
/// return the same list of bills under different top-level keys.
protocol LegislationListResponse: Decodable {
    var items: [LegislationDTO] { get }
}

struct SponsoredLegislationResponse: LegislationListResponse {
    let sponsoredLegislation: [LegislationDTO]
    var items: [LegislationDTO] { sponsoredLegislation }
}

struct CosponsoredLegislationResponse: LegislationListResponse {
    let cosponsoredLegislation: [LegislationDTO]
    var items: [LegislationDTO] { cosponsoredLegislation }
}

struct LegislationDTO: Decodable {
    let congress: Int?
    let type: String?
    let number: String?
    let title: String?
}

// MARK: - Bill wire format

struct BillListResponse: Decodable {
    let bills: [BillDTO]
}

/// The bill detail endpoint's single-bill payload, shaped like a list entry.
struct SingleBillResponse: Decodable {
    let bill: BillDTO
}

/// The bill actions endpoint, whose entries carry the roll-call votes taken on
/// the bill.
struct BillActionsResponse: Decodable {
    let actions: [Action]

    struct Action: Decodable {
        let text: String?
        let recordedVotes: [RecordedVote]?
        /// "yyyy-MM-dd". Used by the bill timeline (`BillTimeline`).
        let actionDate: String?
        /// Congress.gov's coarse category, e.g. "IntroReferral", "Committee",
        /// "Floor", "President", "BecameLaw".
        let type: String?
        let sourceSystem: SourceSystem?

        struct SourceSystem: Decodable {
            /// e.g. "Library of Congress", "House floor actions", "Senate".
            let name: String?
        }

        init(
            text: String?,
            recordedVotes: [RecordedVote]? = nil,
            actionDate: String? = nil,
            type: String? = nil,
            sourceSystem: SourceSystem? = nil
        ) {
            self.text = text
            self.recordedVotes = recordedVotes
            self.actionDate = actionDate
            self.type = type
            self.sourceSystem = sourceSystem
        }
    }

    struct RecordedVote: Decodable {
        let chamber: String?
        let congress: Int?
        let date: String?
        let rollNumber: Int?
        let sessionNumber: Int?
    }
}

struct BillDTO: Decodable {
    let congress: Int?
    let type: String?
    let number: String?
    let title: String?
    let originChamber: String?
    let latestAction: LatestAction?

    struct LatestAction: Decodable {
        let actionDate: String?
        let text: String?
    }
}

// MARK: - House roll-call vote wire format

struct HouseVoteListResponse: Decodable {
    let houseRollCallVotes: [HouseVoteDTO]
}

/// One entry from the roll-call vote list endpoint. Only the fields needed to
/// order the votes and address each detail lookup are decoded.
struct HouseVoteDTO: Decodable {
    var congress: Int?
    let rollCallNumber: Int?
    let sessionNumber: Int?
    let startDate: String?
}

struct HouseVoteDetailResponse: Decodable {
    let houseRollCallVote: HouseVoteDetail
}

/// A single roll call's detail: the question asked, the legislation it
/// concerned, and when it was taken — everything needed to label and classify
/// the vote, without the full member roster.
struct HouseVoteDetail: Decodable {
    var congress: Int?
    let rollCallNumber: Int?
    let sessionNumber: Int?
    let startDate: String?
    let voteQuestion: String?
    let legislationType: String?
    let legislationNumber: String?
}

struct HouseVoteMembersResponse: Decodable {
    let houseRollCallVoteMemberVotes: HouseVoteMemberVotes
}

/// The member-level vote payload: how every House member was recorded, plus the
/// question and outcome that label the tally.
struct HouseVoteMemberVotes: Decodable {
    let results: [MemberVoteDTO]
    let voteQuestion: String?
    let result: String?
    let startDate: String?
}

struct MemberVoteDTO: Decodable {
    let bioguideID: String
    let firstName: String?
    let lastName: String?
    let voteParty: String?
    let voteState: String?
    let voteCast: String?
}

struct SummariesResponse: Decodable {
    let summaries: [SummaryDTO]

    struct SummaryDTO: Decodable {
        let text: String?
        let updateDate: String?
    }
}

/// The bill titles endpoint's payload: every title the bill has carried,
/// tagged by which bill-text version introduced it (e.g. "Short Title(s) as
/// Introduced", "Official Titles as Amended by Senate").
struct BillTitlesResponse: Decodable {
    let titles: [TitleDTO]

    struct TitleDTO: Decodable {
        let title: String?
        let titleType: String?
        let updateDate: String?
    }
}

struct BillDetailResponse: Decodable {
    let bill: BillDetail

    struct BillDetail: Decodable {
        let title: String?
        let policyArea: PolicyArea?

        struct PolicyArea: Decodable {
            let name: String?
        }
    }
}

// MARK: - Bill mapping

extension Bill {
    /// Builds a feed `Bill` from a Congress.gov list entry. The list endpoint
    /// doesn't include a plain-language summary or policy areas, so we surface
    /// the latest action text as the description and leave topics empty.
    init?(dto: BillDTO) {
        guard let rawTitle = dto.title, !rawTitle.isEmpty else { return nil }

        let chamber: Chamber = (dto.originChamber ?? "").localizedCaseInsensitiveContains("senate")
            ? .senate : .house
        let actionText = dto.latestAction?.text

        // A defeated floor vote overrides the usual status inference: the bill is
        // a dead end, so record the chamber that voted it down and the furthest
        // stage it had cleared before failing.
        let failedChamber = Self.failedChamber(fromAction: actionText, origin: chamber)
        let status: BillStatus
        if let failedChamber {
            status = failedChamber == chamber
                // Defeated on its own floor — it had only cleared committee.
                ? .inCommittee
                // Defeated in the other chamber — it must have passed its origin.
                : (chamber == .house ? .passedHouse : .passedSenate)
        } else {
            status = Self.status(fromAction: actionText, chamber: chamber)
        }

        self.init(
            title: Self.displayTitle(type: dto.type, number: dto.number, title: rawTitle),
            summary: actionText ?? "No recent action recorded.",
            chamber: chamber,
            status: status,
            latestActionDate: Self.parseDate(dto.latestAction?.actionDate) ?? Date(),
            topics: [],
            failedChamber: failedChamber,
            congress: dto.congress,
            billType: dto.type,
            billNumber: dto.number
        )
    }

    /// Returns a copy of the bill with its summary and topics replaced by the
    /// enriched detail-endpoint values, keeping the latest-action text only when
    /// no real summary is available. `previousTitle`/`previousSummary` carry the
    /// bill's pre-gut-and-amend name and description, when one was found.
    func withDetails(
        summary newSummary: String?,
        acronymExpansion newExpansion: String? = nil,
        previousTitle: String? = nil,
        previousSummary: String? = nil,
        topics: [String]
    ) -> Bill {
        Bill(
            id: id,
            title: title,
            summary: (newSummary?.isEmpty == false) ? newSummary! : summary,
            acronymExpansion: newExpansion ?? acronymExpansion,
            previousTitle: previousTitle,
            previousSummary: previousSummary,
            chamber: chamber,
            status: status,
            latestActionDate: latestActionDate,
            topics: topics,
            failedChamber: failedChamber,
            congress: congress,
            billType: billType,
            billNumber: billNumber
        )
    }

    /// Formats a bill into its familiar short name, e.g. "Clean Water Act — H.R. 1234".
    /// The title is run through the same statutory-clause cleanup the feed uses,
    /// so the feed, both chambers' voting histories, and the profile bill lists
    /// all render measure names identically.
    static func displayTitle(type: String?, number: String?, title: String) -> String {
        let cleaned = stripStatutoryClauses(title).trimmingCharacters(in: .whitespaces)
        let name = cleaned.isEmpty ? title : cleaned
        guard let number, !number.isEmpty, let prefix = typePrefix(type) else {
            return name
        }
        return "\(name) — \(prefix) \(number)"
    }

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

    /// Infers where the bill sits in the process from its latest action text,
    /// which is the only progress signal the list endpoint provides. `chamber`
    /// is the bill's origin chamber, used to resolve post-passage procedural
    /// actions that don't name the chamber themselves.
    private static func status(fromAction text: String?, chamber: Chamber) -> BillStatus {
        let text = text?.lowercased() ?? ""
        if text.contains("became public law") || text.contains("became law")
            || text.contains("signed by president") {
            return .enacted
        }
        if text.contains("presented to president") || text.contains("to president")
            || text.contains("cleared for white house") {
            return .toPresident
        }
        if text.contains("passed senate") || text.contains("agreed to in senate") {
            return .passedSenate
        }
        if text.contains("passed house") || text.contains("agreed to in house") {
            return .passedHouse
        }
        // After a chamber passes a measure its *latest* action is often clean-up
        // boilerplate or a hand-off to the other chamber — neither of which
        // names the passing chamber — so a just-passed bill like H.R. 7757
        // ("Motion to reconsider laid on the table…") would otherwise sink to
        // "introduced". Treat these as passage, inferring the chamber.
        if text.contains("received in the senate") { return .passedHouse }
        if text.contains("received in the house") { return .passedSenate }
        if text.contains("motion to reconsider laid on the table")
            || text.contains("held at the desk")
            || text.contains("ordered to be engrossed")
            || text.contains("passed/agreed to") {
            return chamber == .house ? .passedHouse : .passedSenate
        }
        if text.contains("committee") || text.contains("referred to") {
            return .inCommittee
        }
        return .introduced
    }

    /// Detects a failed floor vote from the latest-action text, returning the
    /// chamber that defeated the measure — or `nil` when the latest action isn't
    /// a defeat. Only the measure's own passage counts: a rejected passage,
    /// adoption, or cloture vote (a filibuster that blocks a bill in the Senate),
    /// not a procedural motion or a defeated amendment along the way. The chamber
    /// is read from the text, falling back to the bill's origin chamber when the
    /// action doesn't name one.
    private static func failedChamber(fromAction text: String?, origin: Chamber) -> Chamber? {
        let text = text?.lowercased() ?? ""

        let defeated =
            (text.contains("failed") && (text.contains("passage")
                || text.contains("to pass") || text.contains("adoption")
                || text.contains("enactment")))
            || (text.contains("rejected") && (text.contains("passage")
                || text.contains("cloture") || text.contains("motion to proceed")
                || text.contains("concur")))
            || (text.contains("cloture") && (text.contains("not invoked")
                || text.contains("rejected") || text.contains("not agreed to")))
        guard defeated else { return nil }

        if text.contains("senate") { return .senate }
        if text.contains("house") { return .house }
        return origin
    }

    /// Parses a Congress.gov "yyyy-MM-dd" action date.
    private static func parseDate(_ string: String?) -> Date? {
        guard let string else { return nil }
        return billDateFormatter.date(from: string)
    }
}

/// Shared formatter for the ISO-8601 timestamps the roll-call vote endpoints
/// return (e.g. "2026-02-24T14:18:00-05:00").
let voteDateFormatter = ISO8601DateFormatter()

/// Shared formatter for the "yyyy-MM-dd" dates Congress.gov returns.
private let billDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "America/New_York")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private Congress.gov wire
// DTOs, mirroring `UKParliamentService.decode*` / `HistoricalStockPriceService
// .parseChartJSON`: the DTOs stay file-private, but the decode + mapping path
// each endpoint runs is reachable from `CongressServiceWireFormatTests` without
// a live network fixture. Malformed input yields an empty array / `nil` rather
// than throwing, so one bad page can't crash a caller.

extension CongressService {
    /// Decodes a `/member` roster page into `Representative` rows, as
    /// `currentRoster(forState:)` and the nationwide roster fetches do.
    static func decodeMembers(_ data: Data) -> [Representative] {
        guard let payload = try? JSONDecoder().decode(MemberListResponse.self, from: data) else { return [] }
        return payload.members.compactMap(Representative.init(member:))
    }

    /// Decodes a `/bill` list page into feed `Bill` rows (latest-action text
    /// only — the list endpoint carries no summary or policy area), as
    /// `recentBills(limit:offset:)` does before enrichment.
    static func decodeBills(_ data: Data) -> [Bill] {
        guard let payload = try? JSONDecoder().decode(BillListResponse.self, from: data) else { return [] }
        return payload.bills.compactMap { Bill(dto: $0) }
    }

    /// Decodes a single `/bill/{congress}/{type}/{number}` record into its base
    /// `Bill`, as `billDetail(for:)` builds it before enrichment.
    static func decodeBillDetail(_ data: Data) -> Bill? {
        guard let payload = try? JSONDecoder().decode(SingleBillResponse.self, from: data) else { return nil }
        return Bill(dto: payload.bill)
    }

    /// Decodes a `/house-vote/.../members` roll-call payload into a House
    /// `BillVoteTally`, mirroring the roster mapping in `memberTally(...)`.
    /// Returns `nil` on malformed input or an empty roster.
    static func decodeRollCallVote(_ data: Data) -> BillVoteTally? {
        guard let payload = try? JSONDecoder().decode(HouseVoteMembersResponse.self, from: data) else { return nil }
        let votes = payload.houseRollCallVoteMemberVotes
        let members = votes.results.map { dto -> MemberVote in
            let name = [dto.firstName, dto.lastName].compactMap { $0 }.joined(separator: " ")
            return MemberVote(
                id: dto.bioguideID,
                name: name.isEmpty ? dto.bioguideID : name,
                party: CongressService.party(fromCode: dto.voteParty),
                state: dto.voteState ?? "",
                position: CongressService.position(fromCast: dto.voteCast)
            )
        }
        guard !members.isEmpty else { return nil }
        return BillVoteTally(
            chamber: .house,
            question: votes.voteQuestion,
            date: CongressWireDate.parseVoteTimestamp(votes.startDate),
            result: votes.result,
            memberVotes: members
        )
    }
}

/// Test seam over the two shared Congress.gov date formatters. The formatters
/// themselves stay file-scoped; this exposes just the parse paths `Bill(dto:)`
/// (via `billDateFormatter`) and the roll-call tally mapping (via
/// `voteDateFormatter`) run.
enum CongressWireDate {
    /// Parses a Congress.gov "yyyy-MM-dd" action date, interpreted in
    /// America/New_York — the same formatter `Bill(dto:)` uses for
    /// `latestActionDate`.
    static func parseActionDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return billDateFormatter.date(from: raw)
    }

    /// Parses an ISO-8601 roll-call timestamp, e.g. "2026-02-24T14:18:00-05:00".
    static func parseVoteTimestamp(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return voteDateFormatter.date(from: raw)
    }
}

// MARK: - API key pool

/// Shared support for spreading API load across a pool of keys. Several of the
/// app's data sources (Congress.gov, the Census Bureau) enforce per-key rate
/// limits, so bundling more than one key and assigning each install a random
/// one from the pool keeps any single key from hitting its ceiling.
///
/// A key is chosen once per install and remembered in UserDefaults, so a given
/// device keeps using the same key across launches (which keeps that key's
/// rate-limit window stable). New installs draw randomly from the full pool, so
/// adding more keys to `Secrets.plist` automatically spreads future load — no
/// code change required.
///
/// In `Secrets.plist` (and the Info.plist fallback), a service's value may be
/// either a single `<string>` or an `<array>` of `<string>`s; both resolve to a
/// pool. This keeps single-key setups working while allowing a pool.
///
/// This lives here (rather than its own file) because `CongressService.swift`
/// is compiled into both the app and the widget extension targets, so the pool
/// helper is available to both without duplicating target membership.
enum APIKeyPool {
    /// Reads the pool of keys for a service from the bundled `Secrets.plist`,
    /// falling back to the Info.plist entry under the same key. Placeholder
    /// values (equal to `placeholder`) and empties are filtered out, so a fresh
    /// clone carrying the template resolves to an empty pool.
    static func keys(forKey key: String, placeholder: String) -> [String] {
        var candidates = secretsValue(forKey: key) ?? []
        if candidates.isEmpty {
            candidates = infoPlistValue(forKey: key)
        }
        return candidates.filter { !$0.isEmpty && $0 != placeholder }
    }

    /// Returns the key assigned to this install from `pool`, choosing one at
    /// random the first time and persisting the choice under `persistenceKey`.
    /// Re-picks if the remembered key is no longer in the pool (e.g. it was
    /// rotated out). Returns `nil` when the pool is empty.
    static func assignedKey(from pool: [String], persistenceKey: String) -> String? {
        guard !pool.isEmpty else { return nil }
        let defaults = UserDefaults.standard
        if let stored = defaults.string(forKey: persistenceKey), pool.contains(stored) {
            return stored
        }
        guard let chosen = pool.randomElement() else { return nil }
        defaults.set(chosen, forKey: persistenceKey)
        return chosen
    }

    /// Reads a string or array-of-strings value from the bundled `Secrets.plist`.
    /// Returns `nil` when the file or key is missing (e.g. on a fresh clone).
    private static func secretsValue(forKey key: String) -> [String]? {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dict = plist as? [String: Any] else {
            return nil
        }
        return stringList(from: dict[key])
    }

    /// Reads a string or array-of-strings value from the app's Info.plist.
    private static func infoPlistValue(forKey key: String) -> [String] {
        stringList(from: Bundle.main.object(forInfoDictionaryKey: key)) ?? []
    }

    /// Normalizes a plist value that may be a single string or an array of
    /// strings into a flat list of strings.
    private static func stringList(from value: Any?) -> [String]? {
        if let string = value as? String {
            return [string]
        }
        if let array = value as? [String] {
            return array
        }
        return nil
    }
}
