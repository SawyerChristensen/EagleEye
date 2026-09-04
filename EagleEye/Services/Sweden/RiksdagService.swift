//
//  RiksdagService.swift
//  EagleEye
//
//  A thin client for the Riksdag (Sweden's unicameral national parliament) via
//  its official open-data API at `data.riksdagen.se`, mirroring how
//  `CongressService` consumes Congress.gov and how `TweedeKamerService` /
//  `BrazilCongressService` / `OireachtasService` consume their national sources.
//  The API is keyless (no key plumbing, like the UK / Ireland / Brazil / Dutch
//  clients) and returns JSON when asked with `&utformat=json`.
//
//  ---------------------------------------------------------------------------
//  Endpoints used
//  ---------------------------------------------------------------------------
//    • /personlista/    — the member roster. `rost`-free flat list of `person`
//                         rows: `intressent_id`, `tilltalsnamn` + `efternamn`,
//                         `parti`, `valkrets`, `status`, `bild_url_192`.
//    • /dokumentlista/  — legislative documents. Filtered to `doktyp=prop`
//                         (regeringsproposition — government bills) for the feed;
//                         a later subtask can widen it to `mot` (motions).
//    • /voteringlista/  — recorded votes. Every vote is a roll-call: one row per
//                         member (`rost` = Ja/Nej/Avstår/Frånvarande).
//                         `gruppering=votering_id` collapses to one aggregate
//                         row per vote; a `votering_id` filter returns the full
//                         per-member roll.
//
//  ---------------------------------------------------------------------------
//  Scope
//  ---------------------------------------------------------------------------
//  The Riksdag is unicameral (the Andra kammaren was abolished in 1971), so —
//  unlike `OireachtasService` (Seanad), `BundestagParliamentService` (Bundesrat),
//  `BrazilCongressService` (Senado), and `TweedeKamerService` (Eerste Kamer) —
//  there is no deferred upper chamber.
//
//  ---------------------------------------------------------------------------
//  Endpoint shapes — verified live against data.riksdagen.se on 2026-09-04
//  ---------------------------------------------------------------------------
//    • /dokumentlista/  — matches the DTO as modelled: a `dokumentlista` object
//                         with `@nasta_sida` (an absolute `http://…` page link)
//                         and a `dokument` array; each row carries `dok_id`,
//                         `titel`, `undertitel`, `summary`/`notis`, `rm`,
//                         `beteckning`, `dokumentnamn`, `doktyp`/`subtyp`,
//                         `organ`, `status`, `datum` (bare `yyyy-MM-dd`),
//                         `dokument_url_html`.
//    • /dokument/<id>.json — wraps the row in `dokumentstatus.dokument`. It uses
//                         `subtitel` (not `undertitel`), adds `mottagare` (the
//                         receiving committee, e.g. "SkU" — `organ` on a prop is
//                         the originating ministry), and OMITS `summary`/`notis`
//                         (it carries the full `html` instead). `datum` here is
//                         `yyyy-MM-dd HH:mm:ss`.
//    • /personlista/    — `rdlstatus=tjanst` does NOT narrow to the sitting
//                         ~349; it returns the whole current-mandate roster
//                         (~650 rows) including former members whose `status`
//                         reads "Tidigare riksdagsledamot". The `SwedenMember`
//                         mapping filters on `status` to keep only serving
//                         members / serving substitutes.
//    • /voteringlista/  — with `gruppering=votering_id` each row carries ONLY
//                         `votering_id` + `Ja`/`Nej`/`Avstår`/`Frånvarande`
//                         (a zero tally comes back as `""`), and the endpoint
//                         ignores `sort`/`sortorder` — rows come back ordered by
//                         `votering_id`. So the grouped feed has no per-vote
//                         label/date; that detail (and the per-member roll)
//                         comes from `voteDetail(voteID:)`, whose ungrouped rows
//                         carry `beteckning`, `punkt`, `avser`, `rm`, `namn`,
//                         `parti`, `valkrets`, `rost`, and `systemdatum` (there
//                         is no `datum` field on a votering row).
//
//  The Riksdag's JSON renders a one-element collection as a bare object instead
//  of a single-element array; `RiksdagFlexibleList` decodes either shape. Fields
//  the API returns but the app has no use for are simply left out of the DTOs
//  (every property is optional, so that is safe).
//
//  Scaffolding for the "implement Politica for Sweden" expansion (see
//  `docs/InternationalExpansion.md`); nothing wires these methods into the UI
//  yet.
//

import Foundation

/// Loads Riksdag members, government bills, and recorded votes from the Swedish
/// parliament's keyless open-data API.
struct RiksdagService {
    var session: URLSession = NetworkingSession.shared

    private static let base = "https://data.riksdagen.se"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build a Riksdag API request."
            case .badResponse(let code):
                "The Riksdag API returned HTTP \(code)."
            case .decodeFailed:
                "The Riksdag API returned an unexpected response."
            }
        }
    }

    // MARK: - Members

    /// The currently-sitting Riksdag members, sorted by surname.
    ///
    /// `/personlista/?utformat=json&rdlstatus=tjanst` is the ~349-row serving
    /// roster; rows without a party code, or whose `status` doesn't read as a
    /// sitting member / substitute, are dropped defensively (the `rdlstatus`
    /// filter is applied server-side too but the exact accepted value still
    /// needs a live check).
    func currentMembers() async throws -> [SwedenMember] {
        var components = URLComponents(string: "\(Self.base)/personlista/")!
        components.queryItems = [
            URLQueryItem(name: "utformat", value: "json"),
            URLQueryItem(name: "rdlstatus", value: "tjanst"),
        ]

        let payload = try await fetch(RDPersonListResponse.self, url: components.url)
        let rows = payload.personlista?.person?.elements ?? []
        let members = rows.compactMap { SwedenMember(dto: $0) }

        return members.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - Bills (government propositions)

    /// The most recently published government bills (`/dokumentlista/` filtered
    /// to `doktyp=prop`), most-recent first.
    ///
    /// - Parameter limit: how many documents to keep.
    func recentBills(limit: Int = 40) async throws -> [SwedenBill] {
        let take = max(limit, 1)
        var components = URLComponents(string: "\(Self.base)/dokumentlista/")!
        components.queryItems = [
            URLQueryItem(name: "doktyp", value: "prop"),
            URLQueryItem(name: "utformat", value: "json"),
            URLQueryItem(name: "sort", value: "datum"),
            URLQueryItem(name: "sortorder", value: "desc"),
            URLQueryItem(name: "sz", value: String(take)),
            URLQueryItem(name: "p", value: "1"),
        ]

        var url = components.url
        var bills: [SwedenBill] = []

        for _ in 0..<10 {
            let payload = try await fetch(RDDokumentListResponse.self, url: url)
            let rows = payload.dokumentlista?.dokument?.elements ?? []
            bills += rows.compactMap { SwedenBill(dto: $0) }
            if bills.count >= take { break }

            guard let next = RiksdagService.normalizeURLString(payload.dokumentlista?.nextPage),
                  let nextURL = URL(string: next), nextURL != url else { break }
            url = nextURL
        }

        return Array(bills.prefix(take))
    }

    /// Full detail for one document, identified by its `dok_id`. The
    /// `/dokument/<id>.json` endpoint carries the same fields as a list row plus
    /// the longer text the feed omits.
    func billDetail(documentID: String) async throws -> SwedenBill {
        let id = documentID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { throw ServiceError.badURL }

        let components = URLComponents(string: "\(Self.base)/dokument/\(id).json")!
        let dto = try await fetch(RDDokumentDetailResponse.self, url: components.url)
        guard let row = dto.dokumentstatus?.dokument ?? dto.dokument,
              let bill = SwedenBill(dto: row) else { throw ServiceError.decodeFailed }
        return bill
    }

    // MARK: - Votes (voteringar)

    /// The recorded votes for the current riksmöte. Requested with
    /// `gruppering=votering_id` so each row is the aggregate tally for one vote
    /// (no per-member breakdown — that comes from `voteDetail(voteID:)`).
    ///
    /// Live check (2026-09-04): the grouped endpoint ignores `sort`/`sortorder`
    /// and returns rows ordered by `votering_id`, and a grouped row carries only
    /// the id and the four tallies — no `beteckning`/`punkt`/`avser`/`datum`. So
    /// these rows have `designation == voteID` and a `nil` `date` until
    /// `voteDetail(voteID:)` fills them in from the ungrouped roll.
    ///
    /// - Parameter limit: how many votes to keep.
    func recentVotes(limit: Int = 40) async throws -> [SwedenVote] {
        let take = max(limit, 1)
        var components = URLComponents(string: "\(Self.base)/voteringlista/")!
        components.queryItems = [
            URLQueryItem(name: "rm", value: RiksdagRiksmote.current),
            URLQueryItem(name: "utformat", value: "json"),
            URLQueryItem(name: "gruppering", value: "votering_id"),
            URLQueryItem(name: "sort", value: "datum"),
            URLQueryItem(name: "sortorder", value: "desc"),
        ]

        let payload = try await fetch(RDVoteringListResponse.self, url: components.url)
        let rows = payload.voteringlista?.votering?.elements ?? []
        return Array(rows.compactMap { SwedenVote(groupedDTO: $0) }.prefix(take))
    }

    /// One recorded vote in full: its aggregate tally plus the per-member roll,
    /// identified by the `votering_id`.
    func voteDetail(voteID: String) async throws -> SwedenVote {
        let id = voteID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { throw ServiceError.badURL }

        var components = URLComponents(string: "\(Self.base)/voteringlista/")!
        components.queryItems = [
            URLQueryItem(name: "votering_id", value: id),
            URLQueryItem(name: "utformat", value: "json"),
        ]

        let payload = try await fetch(RDVoteringListResponse.self, url: components.url)
        let rows = payload.voteringlista?.votering?.elements ?? []
        guard let vote = SwedenVote(memberRollDTOs: rows, voteID: id) else {
            throw ServiceError.decodeFailed
        }
        return vote
    }

    // MARK: - Request plumbing

    /// Performs a GET and decodes the JSON body, mirroring
    /// `TweedeKamerService.fetch(_:url:)` / `BrazilCongressService.fetch(_:url:)`.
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

    /// The API hands back page links and asset URLs protocol-relative
    /// ("//data.riksdagen.se/...") or occasionally bare, and the absolute links
    /// it does return (`@nasta_sida`, `votering_url_xml`, …) come over `http://`;
    /// this makes an absolute `https` string or returns `nil`.
    static func normalizeURLString(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if raw.hasPrefix("https://") { return raw }
        if raw.hasPrefix("http://") { return "https://" + raw.dropFirst("http://".count) }
        if raw.hasPrefix("//") { return "https:\(raw)" }
        if raw.hasPrefix("/") { return "https://data.riksdagen.se\(raw)" }
        return raw
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `TweedeKamerService` / `BrazilCongressService`: the DTOs stay
// file-private, but the decode + mapping path each endpoint runs is reachable
// from `RiksdagServiceTests` without a live network fixture. Malformed input
// yields an empty array / `nil` rather than throwing.

extension RiksdagService {
    /// Decodes a `/personlista/` response into roster rows, matching what
    /// `currentMembers()` maps its page through.
    static func decodeMembers(_ data: Data) -> [SwedenMember] {
        guard let payload = try? JSONDecoder().decode(RDPersonListResponse.self, from: data) else { return [] }
        return (payload.personlista?.person?.elements ?? []).compactMap { SwedenMember(dto: $0) }
    }

    /// Decodes a `/dokumentlista/` response into feed rows (without the
    /// `prefix(limit)` `recentBills(limit:)` then applies).
    static func decodeBills(_ data: Data) -> [SwedenBill] {
        guard let payload = try? JSONDecoder().decode(RDDokumentListResponse.self, from: data) else { return [] }
        return (payload.dokumentlista?.dokument?.elements ?? []).compactMap { SwedenBill(dto: $0) }
    }

    /// Decodes a `/dokument/<id>.json` response into one document.
    static func decodeBillDetail(_ data: Data) -> SwedenBill? {
        guard let payload = try? JSONDecoder().decode(RDDokumentDetailResponse.self, from: data) else { return nil }
        guard let row = payload.dokumentstatus?.dokument ?? payload.dokument else { return nil }
        return SwedenBill(dto: row)
    }

    /// Decodes a grouped (`gruppering=votering_id`) `/voteringlista/` response
    /// into aggregate vote rows.
    static func decodeVotes(_ data: Data) -> [SwedenVote] {
        guard let payload = try? JSONDecoder().decode(RDVoteringListResponse.self, from: data) else { return [] }
        return (payload.voteringlista?.votering?.elements ?? []).compactMap { SwedenVote(groupedDTO: $0) }
    }

    /// Decodes an ungrouped `/voteringlista/?votering_id=…` response (one row per
    /// member) into a single vote with its per-member roll.
    static func decodeVoteDetail(_ data: Data, voteID: String) -> SwedenVote? {
        guard let payload = try? JSONDecoder().decode(RDVoteringListResponse.self, from: data) else { return nil }
        return SwedenVote(memberRollDTOs: payload.voteringlista?.votering?.elements ?? [], voteID: voteID)
    }
}

// MARK: - Riksmöte

/// The riksmöte (parliamentary year) label the Riksdag uses, e.g. "2025/26". The
/// year runs from the second week of September, so before September the current
/// riksmöte still starts in the previous calendar year.
enum RiksdagRiksmote {
    static func label(for date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let month = calendar.component(.month, from: date)
        let year = calendar.component(.year, from: date)
        let start = month >= 9 ? year : year - 1
        let end = (start + 1) % 100
        return String(format: "%d/%02d", start, end)
    }

    static var current: String { label(for: Date()) }
}

// MARK: - Date parsing

/// Riksdag timestamps come as "2026-03-15 00:00:00" or a bare "2026-03-15"
/// (Europe/Stockholm local time). This tries each and returns `nil` rather than
/// throwing so one odd row can't fail a page.
enum RiksdagDate {
    private static let dateTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Stockholm")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Stockholm")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let iso = ISO8601DateFormatter()

    static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if let stamp = dateTime.date(from: raw) { return stamp }
        if raw.count == 10, let stamp = day.date(from: raw) { return stamp }
        if let stamp = iso.date(from: raw) { return stamp }
        return day.date(from: String(raw.prefix(10)))
    }
}

// MARK: - Wire format
//
// All DTOs are `RD`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. Every field is optional
// so a schema addition can't break decoding.

/// The Riksdag renders a one-element collection as a bare object rather than a
/// single-element array. This decodes either shape (or a missing/`null` value)
/// into an array.
private struct RiksdagFlexibleList<Element: Decodable>: Decodable {
    let elements: [Element]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            elements = []
        } else if let many = try? container.decode([Element].self) {
            elements = many
        } else if let one = try? container.decode(Element.self) {
            elements = [one]
        } else {
            elements = []
        }
    }
}

// MARK: personlista

private struct RDPersonListResponse: Decodable {
    let personlista: RDPersonlista?
}

private struct RDPersonlista: Decodable {
    let person: RiksdagFlexibleList<RDPersonDTO>?
}

private struct RDPersonDTO: Decodable {
    let intressentID: String?
    let tilltalsnamn: String?
    let efternamn: String?
    let parti: String?
    let valkrets: String?
    let kon: String?
    let foddAr: String?
    let status: String?
    let bildURL192: String?

    enum CodingKeys: String, CodingKey {
        case intressentID = "intressent_id"
        case tilltalsnamn
        case efternamn
        case parti
        case valkrets
        case kon
        case foddAr = "fodd_ar"
        case status
        case bildURL192 = "bild_url_192"
    }
}

// MARK: dokumentlista

private struct RDDokumentListResponse: Decodable {
    let dokumentlista: RDDokumentlista?
}

private struct RDDokumentlista: Decodable {
    let dokument: RiksdagFlexibleList<RDDokumentDTO>?
    let nextPage: String?

    enum CodingKeys: String, CodingKey {
        case dokument
        case nextPage = "@nasta_sida"
    }
}

/// The `/dokument/<id>.json` detail endpoint wraps the same row in a
/// `dokumentstatus` object; older shapes return it bare under `dokument`.
private struct RDDokumentDetailResponse: Decodable {
    let dokumentstatus: RDDokumentstatus?
    let dokument: RDDokumentDTO?
}

private struct RDDokumentstatus: Decodable {
    let dokument: RDDokumentDTO?
}

private struct RDDokumentDTO: Decodable {
    let id: String?
    let dokID: String?
    let titel: String?
    /// List rows use `undertitel`; the `/dokument/<id>.json` detail uses `subtitel`.
    let undertitel: String?
    let subtitel: String?
    let summary: String?
    let notis: String?
    let rm: String?
    let beteckning: String?
    let dokumentnamn: String?
    let doktyp: String?
    let subtyp: String?
    /// On a government bill `organ` is the originating ministry; the detail
    /// endpoint also carries `mottagare`, the receiving committee (e.g. "SkU").
    let organ: String?
    let mottagare: String?
    let status: String?
    let datum: String?
    let publicerad: String?
    let dokumentURLHTML: String?

    enum CodingKeys: String, CodingKey {
        case id
        case dokID = "dok_id"
        case titel
        case undertitel
        case subtitel
        case summary
        case notis
        case rm
        case beteckning
        case dokumentnamn
        case doktyp
        case subtyp
        case organ
        case mottagare
        case status
        case datum
        case publicerad
        case dokumentURLHTML = "dokument_url_html"
    }
}

// MARK: voteringlista

private struct RDVoteringListResponse: Decodable {
    let voteringlista: RDVoteringlista?
}

private struct RDVoteringlista: Decodable {
    let votering: RiksdagFlexibleList<RDVoteringDTO>?
}

/// One `/voteringlista/` row. A grouped (`gruppering=votering_id`) row carries
/// only `votering_id` + the four tally fields (a zero tally is `""`). An
/// ungrouped roll row carries the per-member fields plus `beteckning` / `punkt`
/// / `avser` / `rm` / `dok_id` and a `systemdatum` timestamp — there is no
/// `datum` field on a votering row, though `datum` is kept as a tolerant
/// fallback in case a future response adds one.
private struct RDVoteringDTO: Decodable {
    let voteringID: String?
    let dokID: String?
    let rm: String?
    let beteckning: String?
    let punkt: String?
    let avser: String?
    let datum: String?
    let systemdatum: String?
    // Grouped tallies (strings in the JSON; "" for a zero count).
    let ja: String?
    let nej: String?
    let avstar: String?
    let franvarande: String?
    // Per-member roll fields.
    let intressentID: String?
    let namn: String?
    let fornamn: String?
    let efternamn: String?
    let parti: String?
    let valkrets: String?
    let rost: String?

    enum CodingKeys: String, CodingKey {
        case voteringID = "votering_id"
        case dokID = "dok_id"
        case rm
        case beteckning
        case punkt
        case avser
        case datum
        case systemdatum
        case ja = "Ja"
        case nej = "Nej"
        case avstar = "Avstår"
        case franvarande = "Frånvarande"
        case intressentID = "intressent_id"
        case namn
        case fornamn
        case efternamn
        case parti
        case valkrets
        case rost
    }
}

// MARK: - Mapping

private extension SwedenMember {
    /// - Returns: `nil` when the row is missing the id / name / party a roster
    ///   entry needs, or its `status` doesn't read as a sitting member.
    init?(dto: RDPersonDTO) {
        guard let id = dto.intressentID?.trimmedNonEmpty else { return nil }

        let name = [dto.tilltalsnamn?.trimmedNonEmpty, dto.efternamn?.trimmedNonEmpty]
            .compactMap { $0 }
            .joined(separator: " ")
        guard !name.isEmpty else { return nil }

        guard let party = dto.parti?.trimmedNonEmpty else { return nil }

        // Keep sitting members and serving substitutes; drop former members,
        // deceased, leave-of-absence, etc. `/personlista/?rdlstatus=tjanst`
        // returns the whole current-mandate roster, so this is what narrows it
        // to the ~349 currently serving: "Tidigare riksdagsledamot" (former
        // member) contains "riksdagsledamot", so the `former` check is what
        // actually excludes it.
        let status = dto.status?.trimmedNonEmpty
        if let status {
            let lower = status.lowercased()
            let serving = lower.contains("riksdagsledamot") || lower.contains("ersättare")
            let former = lower.contains("tidigare")
            let inactive = lower.contains("avliden") || lower.contains("ledig")
                || lower.contains("föräldraledig") || lower.contains("tjänstledig")
            guard serving, !former, !inactive else { return nil }
        }

        self.init(
            name: name,
            party: party,
            constituency: dto.valkrets?.trimmedNonEmpty,
            personID: id,
            birthYear: dto.foddAr?.trimmedNonEmpty.flatMap { Int($0) },
            gender: dto.kon?.trimmedNonEmpty,
            status: status,
            portraitURLString: RiksdagService.normalizeURLString(dto.bildURL192)
        )
    }
}

private extension SwedenBill {
    init?(dto: RDDokumentDTO) {
        guard let documentID = (dto.dokID ?? dto.id)?.trimmedNonEmpty else { return nil }

        let title = (dto.titel?.trimmedNonEmpty ?? dto.undertitel?.trimmedNonEmpty ?? documentID)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        self.init(
            documentID: documentID,
            title: title.isEmpty ? documentID : title,
            subtitle: dto.undertitel?.trimmedNonEmpty ?? dto.subtitel?.trimmedNonEmpty,
            summary: dto.summary?.trimmedNonEmpty ?? dto.notis?.trimmedNonEmpty,
            parliamentaryYear: dto.rm?.trimmedNonEmpty,
            number: dto.beteckning?.trimmedNonEmpty,
            documentType: dto.dokumentnamn?.trimmedNonEmpty,
            committee: dto.mottagare?.trimmedNonEmpty ?? dto.organ?.trimmedNonEmpty,
            status: dto.status?.trimmedNonEmpty,
            documentKind: (dto.doktyp ?? dto.subtyp)?.trimmedNonEmpty,
            date: RiksdagDate.parse(dto.datum) ?? RiksdagDate.parse(dto.publicerad),
            htmlURLString: RiksdagService.normalizeURLString(dto.dokumentURLHTML)
        )
    }
}

private extension SwedenVote {
    /// Builds an aggregate vote from a grouped (`gruppering=votering_id`) row.
    /// Such a row carries only `votering_id` + the four tallies, so `report` /
    /// `point` / `matter` / `parliamentaryYear` / `date` are all nil here and
    /// come from `voteDetail(voteID:)` — the reads below are kept for the
    /// ungrouped shape and in case a future grouped response widens.
    init?(groupedDTO dto: RDVoteringDTO) {
        guard let id = dto.voteringID?.trimmedNonEmpty else { return nil }
        self.init(
            voteID: id,
            report: dto.beteckning?.trimmedNonEmpty,
            point: dto.punkt?.trimmedNonEmpty,
            matter: dto.avser?.trimmedNonEmpty,
            parliamentaryYear: dto.rm?.trimmedNonEmpty,
            date: RiksdagDate.parse(dto.systemdatum ?? dto.datum),
            yesVotes: Int(dto.ja ?? "") ?? 0,
            noVotes: Int(dto.nej ?? "") ?? 0,
            abstainVotes: Int(dto.avstar ?? "") ?? 0,
            absentVotes: Int(dto.franvarande ?? "") ?? 0,
            memberVotes: []
        )
    }

    /// Builds one vote from an ungrouped roll — one `RDVoteringDTO` per member.
    init?(memberRollDTOs rows: [RDVoteringDTO], voteID: String) {
        let id = voteID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { return nil }

        let mine = rows.filter { ($0.voteringID?.trimmedNonEmpty ?? id) == id }
        guard !mine.isEmpty else { return nil }

        let memberVotes: [SwedenMemberVote] = mine.compactMap { row in
            guard let position = SwedenVotePosition(apiValue: row.rost) else { return nil }
            let name = row.namn?.trimmedNonEmpty
                ?? [row.fornamn?.trimmedNonEmpty, row.efternamn?.trimmedNonEmpty]
                    .compactMap { $0 }.joined(separator: " ").trimmedNonEmpty
                ?? row.intressentID?.trimmedNonEmpty
            guard let name else { return nil }
            return SwedenMemberVote(
                id: row.intressentID?.trimmedNonEmpty ?? name,
                name: name,
                party: row.parti?.trimmedNonEmpty,
                constituency: row.valkrets?.trimmedNonEmpty,
                position: position
            )
        }

        let first = mine.first
        self.init(
            voteID: id,
            report: first?.beteckning?.trimmedNonEmpty,
            point: first?.punkt?.trimmedNonEmpty,
            matter: first?.avser?.trimmedNonEmpty,
            parliamentaryYear: first?.rm?.trimmedNonEmpty,
            date: RiksdagDate.parse(first?.systemdatum ?? first?.datum),
            yesVotes: memberVotes.filter { $0.position == .yes }.count,
            noVotes: memberVotes.filter { $0.position == .no }.count,
            abstainVotes: memberVotes.filter { $0.position == .abstain }.count,
            absentVotes: memberVotes.filter { $0.position == .absent }.count,
            memberVotes: memberVotes
        )
    }
}

// MARK: - Helpers

private extension String {
    /// The string trimmed of surrounding whitespace/newlines, or `nil` when that
    /// leaves it empty.
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
