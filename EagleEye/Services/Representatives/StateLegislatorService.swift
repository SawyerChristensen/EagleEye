//
//  StateLegislatorService.swift
//  EagleEye
//
//  Loads a state's current legislature roster from the LegiScan API, reusing
//  the same API key pool `LegiScanService` draws from (see that file's header
//  for how to configure a key — until one is set, `legislators(forState:)`
//  simply throws, same as `LegiScanService.signedLaws` does today).
//
//  LegiScan has no single operation that returns a state's current people
//  roster directly — `getSessionPeople` needs a session ID, so this first
//  calls `getSessionList` to find the state's current session, then
//  `getSessionPeople` for that session's roster.
//

import Foundation

/// Loads a state legislature's current membership from the LegiScan API.
struct StateLegislatorService {
    var apiKey: String = LegiScanService.configuredAPIKey
    var session: URLSession = NetworkingSession.shared

    enum ServiceError: LocalizedError {
        case missingAPIKey
        case badResponse(Int)
        case noSessionFound

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "No LegiScan API key configured."
            case .badResponse(let code):
                "LegiScan returned HTTP \(code)."
            case .noSessionFound:
                "LegiScan has no legislative session on file for this state."
            }
        }
    }

    /// The current members of the given two-letter state's legislature, both
    /// chambers combined.
    func legislators(forState state: String) async throws -> [StateLegislator] {
        guard !apiKey.isEmpty, apiKey != LegiScanService.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }

        guard let sessionID = try await currentSessionID(forState: state) else {
            throw ServiceError.noSessionFound
        }

        var components = URLComponents(string: "https://api.legiscan.com/")!
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "op", value: "getSessionPeople"),
            URLQueryItem(name: "id", value: String(sessionID)),
        ]
        let payload = try await fetch(SessionPeopleResponse.self, url: components.url)

        return payload.sessionpeople.people
            .compactMap { StateLegislator(personDTO: $0, state: state) }
            .sorted { $0.name < $1.name }
    }

    /// The session ID LegiScan considers current for the given state: the one
    /// among its on-file sessions with the latest start year, preferring one
    /// that hasn't adjourned (`sine_die == 0`) when a tie needs breaking.
    private func currentSessionID(forState state: String) async throws -> Int? {
        var components = URLComponents(string: "https://api.legiscan.com/")!
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "op", value: "getSessionList"),
            URLQueryItem(name: "state", value: state),
        ]
        let payload = try await fetch(SessionListResponse.self, url: components.url)

        // `session_id` is the final tie-break: several sessions routinely share
        // a start year and adjournment state (Texas's 2025 regular session and
        // both of its special sessions), and without it the pick depended on
        // sort stability. IDs rise over time, so the highest is the newest —
        // and the newest roster is the most current one, since a regular
        // session's roster keeps members who have since left office.
        return payload.sessions
            .max { lhs, rhs in
                (lhs.year_start ?? 0, lhs.sine_die == 0 ? 1 : 0, lhs.session_id)
                    < (rhs.year_start ?? 0, rhs.sine_die == 0 ? 1 : 0, rhs.session_id)
            }?
            .session_id
    }

    private func fetch<T: Decodable>(_ type: T.Type, url: URL?) async throws -> T {
        guard let url else { throw URLError(.badURL) }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }

        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - Wire format

private struct SessionListResponse: Decodable {
    let sessions: [SessionDTO]
}

private struct SessionDTO: Decodable {
    let session_id: Int
    let year_start: Int?
    let sine_die: Int?
}

private struct SessionPeopleResponse: Decodable {
    let sessionpeople: SessionPeopleDTO
}

private struct SessionPeopleDTO: Decodable {
    let people: [PersonDTO]
}

/// A single legislator, as `getSessionPeople` reports them. LegiScan
/// normalizes `role_id` to 1 (lower chamber) / 2 (upper chamber) across every
/// state regardless of that state's own chamber naming.
private struct PersonDTO: Decodable {
    let people_id: Int
    let party: String?
    let role_id: Int?
    let name: String?
    let district: String?
}

// MARK: - Mapping

private extension StateLegislator {
    /// - Returns: `nil` when the entry is missing the fields a roster row
    ///   needs to display.
    init?(personDTO dto: PersonDTO, state: String) {
        guard let name = dto.name, !name.isEmpty,
              let district = dto.district, !district.isEmpty else {
            return nil
        }

        self.init(
            name: name,
            party: Self.party(fromLegiScanCode: dto.party),
            chamber: Self.chamber(district: district, roleID: dto.role_id),
            state: state,
            district: district,
            legiscanPeopleID: dto.people_id
        )
    }

    /// The chamber a roster entry sits in. LegiScan normalizes district codes
    /// to "HD-###" / "SD-###" in every state, and that code is kept current;
    /// `role_id` is not — a member who moves from the lower chamber to the
    /// upper keeps `role_id` 1 ("Rep") against their new "SD-" district. Trusting
    /// `role_id` filed 8 of Oregon's 30 senators and 31 of New Jersey's 40 under
    /// the lower chamber (verified against live rosters, 2026-09). So the
    /// district prefix decides, and `role_id` only breaks the tie for a code
    /// with neither prefix.
    static func chamber(district: String, roleID: Int?) -> StateLegislativeChamber {
        let code = district.uppercased()
        if code.hasPrefix("SD") { return .upper }
        if code.hasPrefix("HD") { return .lower }
        return roleID == 2 ? .upper : .lower
    }

    /// Maps LegiScan's party field onto the app's party model. LegiScan uses
    /// single-letter codes ("D"/"R") in most feeds, so this matches on the
    /// leading letter to also tolerate a spelled-out value if one appears.
    static func party(fromLegiScanCode code: String?) -> Party {
        switch code?.uppercased().first {
        case "D": .democrat
        case "R": .republican
        default: .independent
        }
    }
}
