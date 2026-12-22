//
//  LegiScanService.swift
//  EagleEye
//
//  A thin client for the LegiScan API (https://legiscan.com/legiscan), the one
//  free source that aggregates bill status uniformly across all 50 state
//  legislatures the way Congress.gov does for Congress. Powers a governor's
//  "Laws Passed" section (see `GovernorDetailView`) with the newest bills the
//  state's sessions mark as enacted, reading back past the current session
//  when that one hasn't produced a law yet (see `signedLaws`).
//
//  LegiScan's status codes don't separately flag "governor signed" — status 4
//  ("Passed") covers both a signature and a bill that became law without one,
//  with only "vetoed" (5) broken out on its own. So this reads as "not
//  vetoed" rather than "the governor's own pen touched it," which is close
//  enough for a headline list of what took effect on their watch.
//
//  ---------------------------------------------------------------------------
//  Setting up your own LegiScan API key
//  ---------------------------------------------------------------------------
//  The LegiScan API is free (30,000 queries/month per key), but each developer
//  needs their own key. To get one and wire it into the app:
//
//    1. Register a free account and generate a key at
//       https://legiscan.com/legiscan.
//    2. In the EagleEye/EagleEye folder, copy `Secrets.example.plist` to a new
//       file named `Secrets.plist` (same folder) if you haven't already for
//       the other services. `Secrets.plist` is gitignored, so your key never
//       gets committed or pushed to GitHub.
//    3. Add a `LegiScanAPIKey` entry with the key from your account, then
//       build and run.
//
//  Prefer not to use a file? You can instead set the `LEGISCAN_API_KEY`
//  environment variable in your scheme, or add a `LegiScanAPIKey` entry to
//  Info.plist. See `configuredAPIKey` below for the full resolution order.
//
//  Until a real key is configured, every governor's "Laws Passed" section
//  simply stays empty, same as the funders sections without an OpenFEC key.
//

import Foundation

/// Loads a state's recently enacted bills from the LegiScan API.
struct LegiScanService {
    /// Placeholder used when no real key has been configured.
    static let apiKeyPlaceholder = "YOUR_LEGISCAN_API_KEY"

    var apiKey: String = LegiScanService.configuredAPIKey
    var session: URLSession = NetworkingSession.shared
    /// Each session's laws from the last time it was read, so `signedLaws`
    /// asks for a session's master list again only once it has changed.
    var lawCache = LegiScanSessionLawCache()

    /// The most sessions one `signedLaws` call reads, so a state with a run
    /// of short special sessions (Texas held four in 2023) can't turn a first
    /// visit into a dozen requests.
    static let maxSessionsPerLookup = 6

    enum ServiceError: LocalizedError {
        case missingAPIKey
        case badResponse(Int)
        /// LegiScan answered HTTP 200 but with `"status": "ERROR"`.
        case apiError(String)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "No LegiScan API key configured."
            case .badResponse(let code):
                "LegiScan returned HTTP \(code)."
            case .apiError(let message):
                "LegiScan reported an error: \(message)"
            }
        }
    }

    /// The state's newest enacted laws (status 4, bills only), most recent
    /// first. `GovernorDetailView` shows these as "Laws Passed".
    ///
    /// Reads the state's sessions newest first, not just the one LegiScan
    /// calls current. A state's next session goes on file as soon as bills
    /// are prefiled for it, weeks before it convenes, and has no law until
    /// the governor signs its first. Reading only that one, 41 of the 50
    /// governors showed "No signed laws on record" on 2026-12-21. Older
    /// sessions are read until there are `limit` laws, and after that only
    /// one that ran late enough to hold a newer law (a special session
    /// started later can end before the regular session it overlaps).
    ///
    /// A session's master list is downloaded the first time and then only
    /// when its `session_hash` changes, so a repeat visit costs one
    /// `getSessionList` call, plus the current session's list if it moved.
    func signedLaws(forState state: String, limit: Int = 15) async throws -> [StateLaw] {
        guard limit > 0 else { return [] }

        var laws: [StateLaw] = []
        var sessionsRead = 0
        for session in try await sessions(forState: state) where sessionsRead < Self.maxSessionsPerLookup {
            if laws.count >= limit, let yearEnd = session.year_end,
               yearEnd < legiScanCalendar.component(.year, from: laws[limit - 1].dateSigned) {
                continue
            }
            laws += try await enactedLaws(in: session, state: state, limit: limit)
            laws.sort { $0.dateSigned > $1.dateSigned }
            sessionsRead += 1
        }
        return Array(laws.prefix(limit))
    }

    /// A session's newest `limit` laws, from `lawCache` while LegiScan reports
    /// the session unchanged.
    private func enactedLaws(in session: SessionDTO, state: String, limit: Int) async throws -> [StateLaw] {
        let now = Date()
        let laws: [StateLaw]
        if let hash = session.session_hash,
           let cached = lawCache.laws(forSession: session.session_id, hash: hash, limit: limit) {
            laws = cached
        } else {
            // Map before capping: a row that can't be shown (malformed date, no
            // title) must not take up one of the `limit` slots and then vanish.
            let all = try await fetchMasterList(URLQueryItem(name: "id", value: String(session.session_id)))
                .filter(\.isEnactedLaw)
                .compactMap { StateLaw(masterListEntry: $0, state: state) }
                .sorted { $0.dateSigned > $1.dateSigned }
            // Ohio gives a law's effective date, which can be months away,
            // and a date that hasn't come yet can't be when it was signed.
            // Those are kept for later: once their date passes they belong
            // among the newest, and the session's hash needn't change by then.
            laws = all.filter { $0.dateSigned > now } + all.filter { $0.dateSigned <= now }.prefix(limit)
            if let hash = session.session_hash {
                lawCache.store(laws, forSession: session.session_id, hash: hash, limit: limit)
            }
        }
        return Array(laws.filter { $0.dateSigned <= now }.prefix(limit))
    }

    /// The state's sessions, newest first: latest start year, then highest
    /// ID. IDs rise over time, so among sessions that start the same year
    /// (Texas's 2025 regular session and its two special ones) the one
    /// opened last comes first.
    private func sessions(forState state: String) async throws -> [SessionDTO] {
        let payload = try await request(SessionListResponse.self, [
            URLQueryItem(name: "op", value: "getSessionList"),
            URLQueryItem(name: "state", value: state),
        ])
        return (payload.sessions ?? []).sorted {
            ($0.year_start ?? 0, $0.session_id) > ($1.year_start ?? 0, $1.session_id)
        }
    }

    /// Every bill on the state's current session master list, at whatever
    /// stage it's currently at — unlike `signedLaws`, which filters to
    /// passed-only. Powers `StateBillsFeedView`.
    func masterList(forState state: String, limit: Int = 150) async throws -> [StateBill] {
        try await fetchMasterList(URLQueryItem(name: "state", value: state))
            .compactMap { StateBill(masterListEntry: $0, state: state) }
            .sorted { $0.statusDate > $1.statusDate }
            .prefix(limit)
            .map { $0 }
    }

    /// The raw `getMasterList` entries for one session: a state's current one
    /// (`state=XX`) or a given one (`id=NNNN`).
    private func fetchMasterList(_ session: URLQueryItem) async throws -> [MasterListBillDTO] {
        let payload = try await request(MasterListResponse.self, [
            URLQueryItem(name: "op", value: "getMasterList"),
            session,
        ])
        return Array((payload.masterlist ?? [:]).values)
    }

    /// Sends one request to LegiScan and decodes its reply, throwing unless
    /// it is HTTP 2xx with `"status": "OK"`.
    private func request<Payload: LegiScanResponse>(_ type: Payload.Type, _ query: [URLQueryItem]) async throws -> Payload {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }

        var components = URLComponents(string: "https://api.legiscan.com/")!
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)] + query
        guard let url = components.url else { throw URLError(.badURL) }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }

        let payload = try JSONDecoder().decode(Payload.self, from: data)

        // LegiScan reports failures — a bad or exhausted key, an unknown state —
        // as HTTP 200 with `"status": "ERROR"` and no master list. Treated as
        // success, that reads as "this state passed no laws", which is a false
        // statement rather than an empty one.
        guard payload.status.uppercased() == "OK" else {
            throw ServiceError.apiError(Self.sanitized(payload.alert?.message))
        }

        return payload
    }

    /// LegiScan's alert text echoes the request back — caller IP and the full
    /// query string, API key included ("Invalid API key format -- 1.2.3.4 --
    /// /?key=…"). Only the leading description is safe to log or show.
    static func sanitized(_ message: String?) -> String {
        let lead = (message ?? "").components(separatedBy: " -- ").first ?? ""
        let trimmed = lead.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unknown error" : trimmed
    }

    /// Resolves the API key the same way `CongressService.configuredAPIKey`
    /// does: an env var, then a key pool drawn from `Secrets.plist` (or
    /// Info.plist), randomly assigned per install so no single key hits its
    /// monthly ceiling. Falls back to the placeholder, which keeps the "Laws
    /// Passed" section empty rather than throwing on every profile view.
    static var configuredAPIKey: String {
        if let env = ProcessInfo.processInfo.environment["LEGISCAN_API_KEY"], !env.isEmpty {
            return env
        }
        let pool = APIKeyPool.keys(forKey: "LegiScanAPIKey", placeholder: apiKeyPlaceholder)
        if let key = APIKeyPool.assignedKey(from: pool, persistenceKey: "apiKeyPool.legiscan") {
            return key
        }
        return apiKeyPlaceholder
    }
}

// MARK: - Wire format

/// What every LegiScan reply carries: `"OK"` or `"ERROR"`, and on an error an
/// alert saying why.
private protocol LegiScanResponse: Decodable {
    var status: String { get }
    var alert: LegiScanAlert? { get }
}

private struct LegiScanAlert: Decodable {
    let message: String?
}

private struct MasterListResponse: LegiScanResponse {
    let status: String
    let masterlist: [String: MasterListBillDTO]?
    let alert: LegiScanAlert?
}

private struct SessionListResponse: LegiScanResponse {
    let status: String
    let sessions: [SessionDTO]?
    let alert: LegiScanAlert?
}

/// One of a state's sessions, as `getSessionList` reports it.
private struct SessionDTO: Decodable {
    let session_id: Int
    let year_start: Int?
    let year_end: Int?
    /// Changes whenever anything in the session does.
    let session_hash: String?
}

/// A single master-list entry. LegiScan mixes a non-bill `session` object into
/// this same dictionary, keyed by the literal string `"session"` rather than a
/// numeric bill index, so every field here is optional and callers filter on
/// `bill_id` being present to discard it. Every published LegiScan client
/// takes the same approach, since the API has no way to ask it to omit that
/// key.
private struct MasterListBillDTO: Decodable {
    let bill_id: Int?
    let number: String?
    let status_date: String?
    let title: String?
    let description: String?
    let url: String?
    let last_action: String?
    private let status: LegiScanStatusValue?

    var statusCode: Int? { status?.intValue }

    /// Enacted (status 4) and a bill. Resolutions reach status 4 too, once
    /// adopted, and a governor doesn't sign them: on 2026-12-21 all ten of
    /// California's status-4 items in its new session were resolutions like
    /// the Assembly's standing rules. The master list has no bill type, so
    /// `isResolution` reads it from the number and the last action.
    var isEnactedLaw: Bool {
        bill_id != nil && statusCode == 4 && !isResolution
    }

    /// Letters that start a bill's number: HB/SB, California's and Nevada's
    /// AB, plain H/S/A in the states that number bills that way, Iowa's and
    /// Minnesota's HF/SF, Nebraska's LB and Maine's LD. Everything else is a
    /// resolution, memorial or constitutional amendment (HR, SCR, HJR, ACA,
    /// LR, Vermont's JRS, New York's J, K, B and C, and so on).
    private static let billPrefixes: Set<String> = ["H", "S", "A", "HB", "SB", "AB", "HF", "SF", "LB", "LD"]

    /// Checked against every status-4 item in each state's latest sessions on
    /// 2026-12-21: this dropped no law.
    private var isResolution: Bool {
        if let number {
            var letters = String(number.prefix(while: \.isLetter)).uppercased()
            // California's extraordinary-session bills: ABX, SBX.
            if letters.count > 1, letters.hasSuffix("X") { letters.removeLast() }
            if !letters.isEmpty, !Self.billPrefixes.contains(letters) { return true }
        }
        // Rhode Island, the Carolinas and Florida number resolutions H and S
        // like bills, but say in the last action that they were adopted
        // ("Introduced and adopted", "House read and passed", North
        // Carolina's "Ch. Res 2026-9"). An enacted bill's last action is its
        // signing, chapter or effective date instead.
        return last_action?.range(
            of: #"adopted|read and passed|ceremonial reading|\bres\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }
}

/// LegiScan's `status` field is a JSON string in `getMasterList` responses
/// (`"4"`) but a JSON integer in `getBill` responses (`4`). This decodes
/// either representation.
private struct LegiScanStatusValue: Decodable {
    let intValue: Int?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Int.self) {
            intValue = value
        } else if let string = try? container.decode(String.self) {
            intValue = Int(string)
        } else {
            intValue = nil
        }
    }
}

// MARK: - Mapping

/// Shared formatter for the "yyyy-MM-dd" dates LegiScan returns.
private let legiScanDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "America/New_York")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()

/// Reads the year of a date parsed by `legiScanDateFormatter` in that same
/// time zone, so a law dated January 1 counts toward its own year anywhere.
private let legiScanCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = legiScanDateFormatter.timeZone
    return calendar
}()

private extension StateLaw {
    /// - Returns: `nil` when the entry is missing the fields a law needs to
    ///   display (this is also how the mixed-in `session` dictionary entry
    ///   gets filtered out, since it has neither).
    init?(masterListEntry entry: MasterListBillDTO, state: String) {
        guard let rawTitle = entry.title, !rawTitle.isEmpty,
              let dateString = entry.status_date,
              let date = legiScanDateFormatter.date(from: dateString) else {
            return nil
        }

        let title = entry.number.map { "\(rawTitle) — \($0)" } ?? rawTitle
        let summaryText = entry.description?.trimmingCharacters(in: .whitespacesAndNewlines)

        self.init(
            title: title,
            summary: (summaryText?.isEmpty == false) ? summaryText! : rawTitle,
            dateSigned: date,
            state: state,
            sourceURL: entry.url.flatMap(URL.init(string:))
        )
    }
}

private extension StateBill {
    /// - Returns: `nil` when the entry is missing the fields a bill row needs
    ///   to display, or carries a status code this app doesn't recognize
    ///   (this is also how the mixed-in `session` dictionary entry gets
    ///   filtered out, since it has none of these fields).
    init?(masterListEntry entry: MasterListBillDTO, state: String) {
        guard let rawTitle = entry.title, !rawTitle.isEmpty,
              let dateString = entry.status_date,
              let date = legiScanDateFormatter.date(from: dateString),
              let statusCode = entry.statusCode,
              let status = StateBillStatus(rawValue: statusCode) else {
            return nil
        }

        let title = entry.number.map { "\(rawTitle) — \($0)" } ?? rawTitle
        let summaryText = entry.description?.trimmingCharacters(in: .whitespacesAndNewlines)

        self.init(
            title: title,
            summary: (summaryText?.isEmpty == false) ? summaryText! : rawTitle,
            statusDate: date,
            status: status,
            state: state,
            sourceURL: entry.url.flatMap(URL.init(string:))
        )
    }
}
