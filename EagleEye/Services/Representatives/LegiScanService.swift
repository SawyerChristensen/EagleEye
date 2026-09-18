//
//  LegiScanService.swift
//  EagleEye
//
//  A thin client for the LegiScan API (https://legiscan.com/legiscan), the one
//  free source that aggregates bill status uniformly across all 50 state
//  legislatures the way Congress.gov does for Congress. Powers a governor's
//  "Laws Passed" section (see `GovernorDetailView`) with the bills the state's
//  current legislative session master list marks as enacted.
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

    /// Bills the current session's master list marks as passed (status 4),
    /// for the given two-letter state code, most recently enacted first.
    /// `GovernorDetailView` shows the newest handful of these as "Laws Passed".
    func signedLaws(forState state: String, limit: Int = 15) async throws -> [StateLaw] {
        // Map before capping: a row that can't be shown (malformed date, no
        // title) must not take up one of the `limit` slots and then vanish.
        try await fetchMasterList(forState: state)
            .filter { $0.bill_id != nil && $0.statusCode == 4 }
            .compactMap { StateLaw(masterListEntry: $0, state: state) }
            .sorted { $0.dateSigned > $1.dateSigned }
            .prefix(limit)
            .map { $0 }
    }

    /// Every bill on the state's current session master list, at whatever
    /// stage it's currently at — unlike `signedLaws`, which filters to
    /// passed-only. Powers `StateBillsFeedView`.
    func masterList(forState state: String, limit: Int = 150) async throws -> [StateBill] {
        try await fetchMasterList(forState: state)
            .compactMap { StateBill(masterListEntry: $0, state: state) }
            .sorted { $0.statusDate > $1.statusDate }
            .prefix(limit)
            .map { $0 }
    }

    /// The raw `getMasterList` entries for a state's current session.
    private func fetchMasterList(forState state: String) async throws -> [MasterListBillDTO] {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }

        var components = URLComponents(string: "https://api.legiscan.com/")!
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "op", value: "getMasterList"),
            URLQueryItem(name: "state", value: state),
        ]
        guard let url = components.url else { throw URLError(.badURL) }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }

        let payload = try JSONDecoder().decode(MasterListResponse.self, from: data)

        // LegiScan reports failures — a bad or exhausted key, an unknown state —
        // as HTTP 200 with `"status": "ERROR"` and no master list. Treated as
        // success, that reads as "this state passed no laws", which is a false
        // statement rather than an empty one.
        guard payload.status.uppercased() == "OK" else {
            throw ServiceError.apiError(Self.sanitized(payload.alert?.message))
        }

        return Array((payload.masterlist ?? [:]).values)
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

private struct MasterListResponse: Decodable {
    let status: String
    let masterlist: [String: MasterListBillDTO]?
    let alert: Alert?

    struct Alert: Decodable {
        let message: String?
    }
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
    private let status: LegiScanStatusValue?

    var statusCode: Int? { status?.intValue }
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
