//
//  CongressService.swift
//  EagleEye
//
//  A thin client for the Congress.gov API (https://api.congress.gov).
//  Used to load informatin about the current congressional delegation
//
//  ---------------------------------------------------------------------------
//  Setting up your own Congress.gov API key
//  ---------------------------------------------------------------------------
//  The Congress.gov API is free, but each developer needs their own key.
//  To get one and wire it into the app:
//
//    1. Request a key at https://api.congress.gov/sign-up/. It is free and
//       arrives by email, usually within a minute.
//    2. In the EagleEye/EagleEye folder, copy `Secrets.example.plist` to a
//       new file named `Secrets.plist` (same folder). `Secrets.plist` is
//       gitignored, so your key never gets committed or pushed to GitHub.
//    3. Open `Secrets.plist` and replace the `YOUR_CONGRESS_GOV_API_KEY`
//       placeholder with the key from your email, then build and run.
//
//  Prefer not to use a file? You can instead set the `CONGRESS_GOV_API_KEY`
//  environment variable in your scheme, or add a `CongressGovAPIKey` entry to
//  Info.plist. See `configuredAPIKey` below for the full resolution order.
//
//  Until a real key is configured the app falls back to bundled sample data,
//  so it still runs and shows placeholder representatives out of the box.
//
//  This file holds the core service — its stored state, error type, and the
//  shared `getJSON` request plumbing / API-key resolution. The per-topic
//  endpoint methods live in `CongressService+Members.swift`,
//  `CongressService+Voting.swift`, and `CongressService+Bills.swift`; the
//  wire-format DTOs and model mapping live in `CongressService+WireFormat.swift`.
//

import Foundation

/// Loads members of Congress from the Congress.gov API.
struct CongressService {
    /// The Congress currently in session (the 119th covers 2025–2026).
    static let currentCongress = 119

    /// Placeholder used when no real key has been configured.
    static let apiKeyPlaceholder = "YOUR_CONGRESS_GOV_API_KEY"

    var apiKey: String = CongressService.configuredAPIKey
    var session: URLSession = NetworkingSession.shared

    /// Loads senators' voting history from Senate.gov, which publishes the
    /// Senate roll calls that Congress.gov's House-only endpoints omit.
    var senateService = SenateService()

    enum ServiceError: LocalizedError {
        case missingAPIKey
        case badResponse(Int)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "No Congress.gov API key configured."
            case .badResponse(let code):
                "Congress.gov returned HTTP \(code)."
            }
        }
    }

    /// Performs a GET against the Congress.gov API and decodes the response,
    /// appending the shared `format` and `api_key` query items.
    func getJSON<T: Decodable>(
        _ type: T.Type,
        path: String,
        queryItems: [URLQueryItem] = []
    ) async throws -> T {
        var components = URLComponents(string: "https://api.congress.gov/v3/\(path)")!
        components.queryItems = queryItems + [
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "api_key", value: apiKey),
        ]
        guard let url = components.url else { throw URLError(.badURL) }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// Resolves the API key from, in order: the `CONGRESS_GOV_API_KEY`
    /// environment variable, then a key drawn from the pool bundled in the
    /// (gitignored) `Secrets.plist` or the `CongressGovAPIKey` Info.plist entry.
    /// `Secrets.plist` may hold either a single key or an array of keys; when it
    /// holds several, each install is randomly assigned one (see `APIKeyPool`)
    /// so no single key hits its rate limit. Falls back to the placeholder when
    /// none is set, which keeps the app on sample data.
    static var configuredAPIKey: String {
        if let env = ProcessInfo.processInfo.environment["CONGRESS_GOV_API_KEY"],
           !env.isEmpty {
            return env
        }
        let pool = APIKeyPool.keys(forKey: "CongressGovAPIKey", placeholder: apiKeyPlaceholder)
        if let key = APIKeyPool.assignedKey(from: pool, persistenceKey: "apiKeyPool.congressGov") {
            return key
        }
        return apiKeyPlaceholder
    }
}
