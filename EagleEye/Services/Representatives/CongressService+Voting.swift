//
//  CongressService+Voting.swift
//  EagleEye
//
//  Roll-call voting lookups against the Congress.gov `/house-vote` and
//  `/bill/.../actions` endpoints: a member's recent significant floor votes
//  (with the sponsored/cosponsored legislation that rounds out an enriched
//  profile) and a single bill's roll-call tally in both chambers. Split out
//  of `CongressService.swift` to keep the core service file focused on its
//  stored state and shared plumbing.
//

import Foundation

extension CongressService {
    /// Returns a copy of `representative` with its sponsored/cosponsored bill
    /// lists and recent voting history filled in from the member's Congress.gov
    /// endpoints. The lookups run concurrently. Sample members (no Bioguide ID)
    /// and any failed lookup leave the corresponding section unchanged/empty.
    func enrichedProfile(for representative: Representative, limit: Int = 20) async -> Representative {
        guard let bioguideID = representative.bioguideID else { return representative }

        async let sponsored = legislation(
            SponsoredLegislationResponse.self,
            path: "member/\(bioguideID)/sponsored-legislation",
            limit: limit
        )
        async let cosponsored = legislation(
            CosponsoredLegislationResponse.self,
            path: "member/\(bioguideID)/cosponsored-legislation",
            limit: limit
        )
        async let votes = recentVotes(for: representative)

        let (keyVotes, failure) = await votes
        return representative
            .withBills(sponsored: await sponsored, cosponsored: await cosponsored)
            .withVotes(keyVotes, failure: failure)
    }

    /// Loads a member's recent significant votes from the right source: the
    /// House roll calls on Congress.gov for representatives, Senate.gov for
    /// senators (whose votes Congress.gov doesn't cover). `failure` says why a
    /// senator's couldn't be read, so the profile doesn't show "no votes".
    private func recentVotes(for representative: Representative) async -> (votes: [VoteRecord], failure: VoteLoadFailure?) {
        switch representative.office {
        case .senator:
            // Resolve Senate measures' titles through the same Congress.gov
            // lookup the House feed uses, so both chambers' rows read alike.
            var senate = senateService
            senate.today = today
            senate.resolveTitle = { congress, type, number in
                await self.billName(congress: congress, type: type, number: number)
            }
            do {
                return (try await senate.votingHistory(for: representative), nil)
            } catch {
                return ([], error)
            }
        case .representative:
            return (await votingHistory(for: representative), nil)
        }
    }

    // MARK: - Voting history

    /// Returns the member's most recent *significant* House floor votes, newest
    /// first — final passage of a bill or resolution, not the procedural motions
    /// (previous question, motions to recommit, amendments) that make up the
    /// bulk of roll calls.
    ///
    /// The Congress.gov roll-call vote endpoints cover the House of
    /// Representatives only (from the 118th Congress onward), so senators and
    /// sample members (no Bioguide ID) yield an empty list.
    func votingHistory(for representative: Representative, limit: Int = 8) async -> [VoteRecord] {
        guard representative.office == .representative,
              let bioguideID = representative.bioguideID else {
            return []
        }

        // Scan a generous window of recent roll calls — most are procedural —
        // and keep only the significant ones, up to `limit`.
        let candidates = await recentHouseVotes(limit: Self.voteScanWindow)
        let significant = await significantVotes(among: candidates, limit: limit)
        guard !significant.isEmpty else { return [] }

        // Look up this member's position on each kept vote concurrently,
        // restoring the newest-first ordering afterward.
        return await withTaskGroup(of: (Int, VoteRecord?).self) { group in
            for (index, vote) in significant.enumerated() {
                group.addTask { (index, await self.voteRecord(for: bioguideID, on: vote)) }
            }
            var collected: [(Int, VoteRecord)] = []
            for await (index, record) in group {
                if let record { collected.append((index, record)) }
            }
            return collected.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// How many recent roll calls to inspect when looking for significant votes.
    /// Wide enough that the procedural majority still leaves plenty of passage
    /// votes to choose from.
    private static let voteScanWindow = 40

    /// Fetches the most recent House roll-call votes, newest first. Both
    /// sessions are pulled and merged because the list endpoint returns votes in
    /// an arbitrary order and isn't sortable, so the newest `limit` across both
    /// sessions are selected client-side.
    private func recentHouseVotes(limit: Int) async -> [HouseVoteDTO] {
        let votes = await withTaskGroup(of: [HouseVoteDTO].self) { group in
            for congress in Self.recentCongresses(on: today()) {
                for session in 1...2 {
                    group.addTask { await self.houseVotes(congress: congress, session: session) }
                }
            }
            return await group.reduce(into: []) { $0 += $1 }
        }
        return votes
            .sorted { ($0.startDate ?? "") > ($1.startDate ?? "") }
            .prefix(limit)
            .map { $0 }
    }

    /// Loads one session's whole House roll-call vote list. Every page is
    /// needed: the House takes well over 250 votes a year, the endpoint's
    /// maximum per page, and the newest aren't on the first one. Returns what it
    /// has on a failure, and an empty list for a session yet to take place.
    private func houseVotes(congress: Int, session: Int) async -> [HouseVoteDTO] {
        let pageSize = 250
        var votes: [HouseVoteDTO] = []
        while let page = try? await getJSON(
            HouseVoteListResponse.self,
            path: "house-vote/\(congress)/\(session)",
            queryItems: [
                URLQueryItem(name: "limit", value: String(pageSize)),
                URLQueryItem(name: "offset", value: String(votes.count)),
            ]
        ).houseRollCallVotes {
            votes += page.map { vote in
                var vote = vote
                vote.congress = vote.congress ?? congress
                return vote
            }
            guard page.count == pageSize else { break }
        }
        return votes
    }

    /// Fetches each candidate's lightweight detail (which carries the vote's
    /// question) concurrently, keeps only the significant votes, and returns the
    /// newest `limit` of them. The detail endpoint is tiny next to the full
    /// member roster, so classifying here avoids pulling rosters we'd discard.
    private func significantVotes(among candidates: [HouseVoteDTO], limit: Int) async -> [HouseVoteDetail] {
        let details = await withTaskGroup(of: HouseVoteDetail?.self) { group in
            for vote in candidates {
                group.addTask { await self.voteDetail(for: vote) }
            }
            var collected: [HouseVoteDetail] = []
            for await detail in group {
                if let detail { collected.append(detail) }
            }
            return collected
        }

        return details
            .filter { Self.isSignificant(question: $0.voteQuestion) }
            // Require a numbered measure: a passage vote the API hasn't linked to
            // legislation has no bill name to show, so the row would fall back to
            // a bare procedural question — exactly the noise we're filtering out.
            .filter { $0.legislationType?.isEmpty == false && $0.legislationNumber?.isEmpty == false }
            .sorted { ($0.startDate ?? "") > ($1.startDate ?? "") }
            .prefix(limit)
            .map { $0 }
    }

    /// Loads a single roll call's detail (question, legislation, date), without
    /// the full member roster. Returns nil on any failure.
    private func voteDetail(for vote: HouseVoteDTO) async -> HouseVoteDetail? {
        guard let congress = vote.congress, let session = vote.sessionNumber, let number = vote.rollCallNumber else {
            return nil
        }
        let response = try? await getJSON(
            HouseVoteDetailResponse.self,
            path: "house-vote/\(congress)/\(session)/\(number)"
        )
        var detail = response?.houseRollCallVote
        detail?.congress = congress
        return detail
    }

    /// Looks up how a member voted on a single roll call, returning nil when the
    /// member wasn't recorded on it or the lookup fails. The member roster and
    /// the bill's title are fetched concurrently so each row can show the bill's
    /// name rather than the procedural question.
    private func voteRecord(for bioguideID: String, on vote: HouseVoteDetail) async -> VoteRecord? {
        guard let congress = vote.congress, let session = vote.sessionNumber, let number = vote.rollCallNumber else {
            return nil
        }

        async let roster = memberRoster(congress: congress, session: session, rollCall: number)
        async let billName = billName(congress: congress, type: vote.legislationType, number: vote.legislationNumber)

        // Skip the vote unless we have both the member's position and a bill name
        // to show — a nameless row would just read as a procedural question.
        guard let member = (await roster)?.first(where: { $0.bioguideID == bioguideID }),
              let name = await billName else {
            return nil
        }

        return VoteRecord(
            billTitle: Bill.displayTitle(type: vote.legislationType, number: vote.legislationNumber, title: name),
            position: Self.position(fromCast: member.voteCast),
            date: Self.parseVoteDate(vote.startDate) ?? Date(),
            question: Self.question(for: vote),
            congress: congress,
            type: vote.legislationType,
            number: vote.legislationNumber
        )
    }

    /// Fetches how every member was recorded on a roll call. Returns nil on
    /// failure.
    private func memberRoster(congress: Int, session: Int, rollCall: Int) async -> [MemberVoteDTO]? {
        let response = try? await getJSON(
            HouseVoteMembersResponse.self,
            path: "house-vote/\(congress)/\(session)/\(rollCall)/members"
        )
        return response?.houseRollCallVoteMemberVotes.results
    }

    /// Fetches the title of a numbered bill or resolution. Returns nil for votes
    /// not tied to a numbered measure, or on any failure.
    private func billName(congress: Int, type: String?, number: String?) async -> String? {
        guard let type, let number, !number.isEmpty else { return nil }
        let response = try? await getJSON(
            BillDetailResponse.self,
            path: "bill/\(congress)/\(type.lowercased())/\(number)"
        )
        guard let title = response?.bill.title, !title.isEmpty else { return nil }
        return title
    }

    /// Whether a roll call decides the fate of the underlying bill or resolution
    /// — final passage, agreeing to a resolution or conference report, or
    /// concurring in a Senate amendment — rather than a procedural step (the
    /// previous question, a motion to recommit, an amendment, a motion to table).
    ///
    /// Internal: `AlignmentCalculator` and the bill screen's stance verdict use
    /// it too. A bill's "latest roll call" is whatever was voted on last, which
    /// can be a motion to table or a cloture vote — where a Yea can mean the
    /// opposite of supporting the bill.
    static func isSignificant(question: String?) -> Bool {
        guard let question = question?.lowercased() else { return false }
        let passageMarkers = [
            "on passage",
            // The Senate's passage questions for resolutions and conference reports.
            "on the joint resolution",
            "on the concurrent resolution",
            "on the resolution",
            "on the conference report",
            "suspend the rules and pass",
            "suspend the rules and agree",
            "agreeing to the resolution",
            "agreeing to the conference report",
            // Concurring in a Senate amendment clears a bill for the President;
            // matched loosely since the API abbreviates "Amendment" as "Adt".
            "concur",
        ]
        return passageMarkers.contains { question.contains($0) }
    }

    /// The specific floor question put to a vote, e.g. "On Passage".
    private static func question(for vote: HouseVoteDetail) -> String {
        let question = vote.voteQuestion?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (question?.isEmpty == false) ? question! : "Roll call vote"
    }

    /// Maps the House clerk's recorded vote ("Yea"/"Aye", "Nay"/"No", "Present",
    /// "Not Voting") onto the app's simpler position model. Internal (not
    /// `private`) so the `decodeRollCallVote` test seam in `+WireFormat` can
    /// exercise the same mapping.
    static func position(fromCast cast: String?) -> VotePosition {
        switch cast?.lowercased() {
        case "yea", "aye", "yes": .yea
        case "nay", "no": .nay
        case "present": .present
        default: .notVoting
        }
    }

    /// Maps the single-letter party code the vote roster uses ("D"/"R"/"I") onto
    /// the app's party model. Internal (not `private`) so the
    /// `decodeRollCallVote` test seam in `+WireFormat` can exercise the same
    /// mapping.
    static func party(fromCode code: String?) -> Party {
        switch code?.uppercased() {
        case "D": .democrat
        case "R": .republican
        default: .independent
        }
    }

    /// Parses the ISO-8601 timestamps the vote endpoints return, e.g.
    /// "2026-02-24T14:18:00-05:00".
    private static func parseVoteDate(_ string: String?) -> Date? {
        guard let string else { return nil }
        return voteDateFormatter.date(from: string)
    }

    /// Loads a member's sponsored or cosponsored legislation as references that
    /// carry the identifiers needed to open each bill's detail screen. Returns an
    /// empty list on failure.
    private func legislation<T: LegislationListResponse>(
        _ type: T.Type,
        path: String,
        limit: Int
    ) async -> [LegislationRef] {
        guard let response = try? await getJSON(
            type,
            path: path,
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        ) else {
            return []
        }
        return response.items.compactMap { item in
            guard let title = item.title, !title.isEmpty else { return nil }
            return LegislationRef(
                congress: item.congress,
                type: item.type,
                number: item.number,
                title: title
            )
        }
    }

    // MARK: - Bill roll-call tally

    /// Looks up a bill's roll-call votes in both chambers. Resolves the most
    /// recent House roll call (via Congress.gov) and the most recent Senate roll
    /// call (via Senate.gov, which Congress.gov's House-only endpoints omit) to
    /// full member rosters. A bill that cleared both chambers yields both
    /// tallies, most-recent first. When no roster is found it reports how the
    /// bill passed — voice vote, unanimous consent — when the action text says
    /// so, otherwise that no vote was found.
    func billVote(congress: Int, type: String, number: String) async -> BillVoteOutcome {
        // The bill's recorded votes live on its actions, each carrying the
        // chamber and a roll-call number we can resolve to a full member roster.
        guard let actions = await billActions(congress: congress, type: type, number: number) else {
            return .unavailable
        }
        return await billVote(congress: congress, actions: actions)
    }

    /// The bill's raw action feed. Both the roll-call lookup and the History
    /// timeline are built from it, so a caller that wants both fetches it once
    /// and hands it to `billVote(congress:actions:)` and `BillTimeline.make`.
    func billActions(congress: Int, type: String, number: String) async -> BillActionsResponse? {
        try? await getJSON(
            BillActionsResponse.self,
            path: "bill/\(congress)/\(type.lowercased())/\(number)/actions",
            queryItems: [URLQueryItem(name: "limit", value: "250")]
        )
    }

    /// `billVote` for a caller that already holds the bill's action feed. When
    /// the bill's Senate roll call couldn't be read from Senate.gov the outcome
    /// is `.incomplete`, so the screen says so rather than implying the Senate
    /// passed it without a recorded vote.
    func billVote(congress: Int, actions: BillActionsResponse) async -> BillVoteOutcome {
        let recorded = actions.actions.compactMap(\.recordedVotes).flatMap { $0 }
        async let house = latestHouseTally(among: recorded, fallbackCongress: congress)
        async let senate = latestSenateTally(among: recorded, fallbackCongress: congress)

        let senateTally: BillVoteTally?
        var unreadable: Chamber?
        switch await senate {
        case .success(let tally): senateTally = tally
        case .failure: senateTally = nil; unreadable = .senate
        }

        let tallies = [await house, senateTally]
            .compactMap { $0 }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }

        if let unreadable {
            return .incomplete(recorded: tallies, unavailable: unreadable)
        }
        if !tallies.isEmpty {
            return .recorded(tallies)
        }

        // No roll call to show — say how the bill passed, if the record says.
        return .unrecorded(method: Self.passageMethod(fromActions: actions.actions))
    }

    /// Resolves the bill's most recent House roll call to a full roster, or nil
    /// when it has no House recorded vote.
    private func latestHouseTally(
        among recorded: [BillActionsResponse.RecordedVote],
        fallbackCongress: Int
    ) async -> BillVoteTally? {
        let houseVotes = recorded.filter {
            ($0.chamber ?? "").localizedCaseInsensitiveContains("house")
        }
        guard let latest = houseVotes.max(by: { ($0.date ?? "") < ($1.date ?? "") }),
              let session = latest.sessionNumber, let roll = latest.rollNumber else {
            return nil
        }
        return await memberTally(
            congress: latest.congress ?? fallbackCongress, session: session, roll: roll
        )
    }

    /// Resolves the bill's most recent Senate roll call to a full roster via
    /// Senate.gov: nil when it has no Senate recorded vote, a failure when it
    /// has one that couldn't be read.
    private func latestSenateTally(
        among recorded: [BillActionsResponse.RecordedVote],
        fallbackCongress: Int
    ) async -> Result<BillVoteTally?, VoteLoadFailure> {
        let senateVotes = recorded.filter {
            ($0.chamber ?? "").localizedCaseInsensitiveContains("senate")
        }
        guard let latest = senateVotes.max(by: { ($0.date ?? "") < ($1.date ?? "") }),
              let session = latest.sessionNumber, let roll = latest.rollNumber else {
            return .success(nil)
        }
        do {
            return .success(try await senateService.billTally(
                congress: latest.congress ?? fallbackCongress, session: session, rollCall: roll
            ))
        } catch {
            return .failure(error)
        }
    }

    /// Resolves a House roll call to its full member roster and summary. Returns
    /// nil on any failure or when the roster comes back empty.
    private func memberTally(congress: Int, session: Int, roll: Int) async -> BillVoteTally? {
        guard let response = try? await getJSON(
            HouseVoteMembersResponse.self,
            path: "house-vote/\(congress)/\(session)/\(roll)/members"
        ) else {
            return nil
        }

        let payload = response.houseRollCallVoteMemberVotes
        let members = payload.results.map { dto -> MemberVote in
            let name = [dto.firstName, dto.lastName]
                .compactMap { $0 }
                .joined(separator: " ")
            return MemberVote(
                id: dto.bioguideID,
                name: name.isEmpty ? dto.bioguideID : name,
                party: Self.party(fromCode: dto.voteParty),
                state: dto.voteState ?? "",
                position: Self.position(fromCast: dto.voteCast)
            )
        }
        guard !members.isEmpty else { return nil }

        return BillVoteTally(
            chamber: .house,
            question: payload.voteQuestion,
            date: Self.parseVoteDate(payload.startDate),
            result: payload.result,
            memberVotes: members
        )
    }

    /// Reads how a bill cleared the floor from its action text, for bills that
    /// passed without a roll call. The clerk phrases these as "…Agreed to by
    /// voice vote" or "…by Unanimous Consent" / "without objection". Only
    /// actions that record the measure itself passing are considered, so a
    /// procedural voice vote on an amendment along the way isn't mistaken for
    /// the bill's own passage.
    private static func passageMethod(
        fromActions actions: [BillActionsResponse.Action]
    ) -> PassageMethod? {
        for action in actions {
            let text = (action.text ?? "").lowercased()
            guard text.contains("pass") || text.contains("agreed to") else { continue }
            if text.contains("unanimous consent") || text.contains("without objection") {
                return .unanimousConsent
            }
            if text.contains("voice vote") {
                return .voiceVote
            }
        }
        return nil
    }
}
