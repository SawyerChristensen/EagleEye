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
    /// A state's sitting members, and the Congress the list is for. District
    /// numbers only mean something together with the Congress they belong to:
    /// several states redrew their maps between the 119th and the 120th.
    struct StateRoster {
        let congress: Int
        let members: [Representative]
    }

    /// Fetches the current delegation for a state, identified by its
    /// two-letter postal code (e.g. "CA"): its senators and all of its House
    /// members. In the first days of a new Congress, before Congress.gov has
    /// listed that Congress's members, the previous one's roster stands in.
    func currentRoster(forState stateCode: String) async throws -> StateRoster {
        var partial: StateRoster?
        for congress in Self.recentCongresses(on: today()) {
            let members = try await memberPage("\(congress)/\(stateCode)").members
            let roster = StateRoster(congress: congress, members: members)
            if members.contains(where: { $0.office == .representative }) { return roster }
            if partial == nil, !members.isEmpty { partial = roster }
        }
        return partial ?? StateRoster(congress: Self.congress(on: today()), members: [])
    }

    /// One chamber's sitting members nationwide, and the Congress the list is
    /// for. The district map draws that Congress's lines under the House list.
    struct NationalRoster: Codable, Equatable {
        let congress: Int
        let members: [Representative]
    }

    /// Fetches every current member of the House of Representatives nationwide
    /// — independent of any one state — so the district map can fill in every
    /// congressional district with its representative's party color, not just
    /// the user's own.
    func currentHouseRoster() async throws -> NationalRoster {
        // 435 seats plus six delegates, less the odd vacancy.
        try await nationwideRoster(expecting: 400) { $0.office == .representative }
    }

    /// Fetches every current U.S. Senator nationwide — independent of any one
    /// state — so the district map's state-level sheet can show a tapped
    /// state's two senators without a per-tap network round trip.
    func currentSenateRoster() async throws -> NationalRoster {
        try await nationwideRoster(expecting: 90) { $0.office == .senator }
    }

    /// The newest nationwide roster with at least `minimum` members in it, so a
    /// new Congress's half-published list doesn't blank most of the map. Falls
    /// back to the fullest one when none is complete.
    private func nationwideRoster(
        expecting minimum: Int, where belongs: (Representative) -> Bool
    ) async throws -> NationalRoster {
        var fullest = NationalRoster(congress: Self.congress(on: today()), members: [])
        for congress in Self.recentCongresses(on: today()) {
            let members = try await allMembers(ofCongress: congress).filter(belongs)
            let roster = NationalRoster(congress: congress, members: members)
            if members.count >= minimum { return roster }
            if members.count > fullest.members.count { fullest = roster }
        }
        return fullest
    }

    /// Pages through the bulk member-roster endpoint (up to 250 per page).
    private func allMembers(ofCongress congress: Int) async throws -> [Representative] {
        var offset = 0
        var members: [Representative] = []
        while true {
            let page = try await memberPage("\(congress)", offset: offset)
            members += page.members
            guard page.count == Self.memberPageSize else { return members }
            offset += Self.memberPageSize
        }
    }

    private static let memberPageSize = 250

    /// One page of `/member/congress/{path}`. `count` is the page's raw length,
    /// before rows that can't be mapped are dropped, which is what paging needs.
    private func memberPage(
        _ path: String, offset: Int = 0
    ) async throws -> (members: [Representative], count: Int) {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }
        let payload = try await getJSON(
            MemberListResponse.self,
            path: "member/congress/\(path)",
            queryItems: [
                URLQueryItem(name: "currentMember", value: "true"),
                URLQueryItem(name: "limit", value: String(Self.memberPageSize)),
                URLQueryItem(name: "offset", value: String(offset)),
            ]
        )
        return (payload.members.compactMap(Representative.init(member:)), payload.members.count)
    }
}
