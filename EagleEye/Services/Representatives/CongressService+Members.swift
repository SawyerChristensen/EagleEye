//
//  CongressService+Members.swift
//  EagleEye
//
//  Member-roster lookups against the Congress.gov `/member` endpoints:
//  a single state's delegation and the full nationwide House/Senate rosters
//  the district map needs. Split out of `CongressService.swift` to keep the
//  core service file focused on its stored state and shared plumbing.
//

import Foundation

extension CongressService {
    /// Fetches the current delegation for a state, identified by its
    /// two-letter postal code (e.g. "CA"). Returns the state's senators and
    /// all of its House members.
    func currentMembers(forState stateCode: String) async throws -> [Representative] {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }

        var components = URLComponents(
            string: "https://api.congress.gov/v3/member/congress/\(Self.currentCongress)/\(stateCode)"
        )!
        components.queryItems = [
            URLQueryItem(name: "currentMember", value: "true"),
            URLQueryItem(name: "limit", value: "250"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "api_key", value: apiKey),
        ]

        guard let url = components.url else {
            throw URLError(.badURL)
        }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }

        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }

        let payload = try JSONDecoder().decode(MemberListResponse.self, from: data)
        return payload.members.compactMap(Representative.init(member:))
    }

    /// Fetches every current member of the House of Representatives nationwide
    /// — independent of any one state — so the district map can fill in every
    /// congressional district with its representative's party color, not just
    /// the user's own. Paginates the bulk member-roster endpoint (up to 250
    /// members per page), which the per-state `currentMembers(forState:)`
    /// lookup above doesn't use.
    func allCurrentHouseMembers() async throws -> [Representative] {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }

        let pageSize = 250
        var offset = 0
        var members: [Representative] = []

        while true {
            var components = URLComponents(
                string: "https://api.congress.gov/v3/member/congress/\(Self.currentCongress)"
            )!
            components.queryItems = [
                URLQueryItem(name: "currentMember", value: "true"),
                URLQueryItem(name: "limit", value: String(pageSize)),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "format", value: "json"),
                URLQueryItem(name: "api_key", value: apiKey),
            ]
            guard let url = components.url else { throw URLError(.badURL) }

            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
                throw ServiceError.badResponse((response as? HTTPURLResponse)?.statusCode ?? -1)
            }

            let payload = try JSONDecoder().decode(MemberListResponse.self, from: data)
            members += payload.members.compactMap(Representative.init(member:)).filter {
                $0.office == .representative
            }

            guard payload.members.count == pageSize else { break }
            offset += pageSize
        }

        return members
    }

    /// Fetches every current U.S. Senator nationwide — independent of any one
    /// state — so the district map's state-level sheet can show a tapped
    /// state's two senators without a per-tap network round trip. Mirrors
    /// `allCurrentHouseMembers()`, just filtered to the Senate.
    func allCurrentSenateMembers() async throws -> [Representative] {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }

        let pageSize = 250
        var offset = 0
        var members: [Representative] = []

        while true {
            var components = URLComponents(
                string: "https://api.congress.gov/v3/member/congress/\(Self.currentCongress)"
            )!
            components.queryItems = [
                URLQueryItem(name: "currentMember", value: "true"),
                URLQueryItem(name: "limit", value: String(pageSize)),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "format", value: "json"),
                URLQueryItem(name: "api_key", value: apiKey),
            ]
            guard let url = components.url else { throw URLError(.badURL) }

            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
                throw ServiceError.badResponse((response as? HTTPURLResponse)?.statusCode ?? -1)
            }

            let payload = try JSONDecoder().decode(MemberListResponse.self, from: data)
            members += payload.members.compactMap(Representative.init(member:)).filter {
                $0.office == .senator
            }

            guard payload.members.count == pageSize else { break }
            offset += pageSize
        }

        return members
    }
}
