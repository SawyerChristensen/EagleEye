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

import Foundation

/// Loads members of Congress from the Congress.gov API.
struct CongressService {
    /// The Congress currently in session (the 119th covers 2025–2026).
    static let currentCongress = 119

    /// Placeholder used when no real key has been configured.
    static let apiKeyPlaceholder = "YOUR_CONGRESS_GOV_API_KEY"

    var apiKey: String = CongressService.configuredAPIKey
    var session: URLSession = .shared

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

    /// Loads the full detail for a referenced bill — its plain-language summary,
    /// policy area, status, and latest action — for the profile's bill detail
    /// screen. Returns nil for references without identifiers (e.g. sample data)
    /// or on any failure.
    func billDetail(for reference: LegislationRef) async -> Bill? {
        guard let congress = reference.congress,
              let type = reference.type, !type.isEmpty,
              let number = reference.number, !number.isEmpty else {
            return nil
        }

        let path = "bill/\(congress)/\(type.lowercased())/\(number)"
        guard let response = try? await getJSON(SingleBillResponse.self, path: path),
              let base = Bill(dto: response.bill) else {
            return nil
        }

        if Self.isSubstituteAmendment(actionText: response.bill.latestAction?.text) {
            return await priorVersion(of: base, currentTitle: response.bill.title ?? base.title, path: path)
        }

        async let summary = latestSummaryText(path: path)
        async let policyArea = policyAreaName(path: path)

        let rawSummary = await summary
        return base.withDetails(
            summary: rawSummary.map { Self.cleanedSummary($0, title: response.bill.title) },
            acronymExpansion: rawSummary.flatMap {
                Self.acronymExpansion(fromSummary: $0, shortTitle: base.displayName)
            },
            topics: (await policyArea).map { [$0] } ?? []
        )
    }

    /// Fetches the bills most recently acted on in the current Congress, newest
    /// first. These power the home feed of legislation moving through Congress.
    /// `offset` skips past bills already ranked ahead of this slice, so callers
    /// can page through the importance-ranked pool for "load more" behavior.
    func recentBills(limit: Int = 20, offset: Int = 0) async throws -> [Bill] {
        guard !apiKey.isEmpty, apiKey != Self.apiKeyPlaceholder else {
            throw ServiceError.missingAPIKey
        }

        // The list endpoint can only sort by updateDate (when a record was last
        // touched), not by latest *action*. Worse, Congress.gov periodically runs
        // bulk administrative updates that re-stamp hundreds of stale records with
        // a fresh updateDate, flooding the top of the sorted list with bills whose
        // real actions are weeks old. A shallow fetch fills entirely with that
        // flood and buries genuinely recent floor activity past the ceiling, so we
        // pull the full 250-record page Congress.gov allows, rank it by importance,
        // then enrich only the bills we'll show — keeping detail volume bounded.
        let poolLimit = min(250, max((limit + offset) * 5, 250))

        var components = URLComponents(
            string: "https://api.congress.gov/v3/bill/\(Self.currentCongress)"
        )!
        components.queryItems = [
            URLQueryItem(name: "sort", value: "updateDate+desc"),
            URLQueryItem(name: "limit", value: String(poolLimit)),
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

        let payload = try JSONDecoder().decode(BillListResponse.self, from: data)

        // Build base bills (latest-action text only) from the whole pool and
        // rank them by importance — legislative progress plus recency of the
        // latest *action* — so the most consequential, recently-acted-on bills
        // win the limited slots regardless of when their record was last touched.
        // Ceremonial bills (post office renamings, etc.) are dropped before
        // ranking so they never displace substantive legislation in the feed.
        let ranked = payload.bills
            .filter { !Self.isCeremonial(title: $0.title) }
            .compactMap { dto in Bill(dto: dto).map { (dto, $0) } }
            .sorted { $0.1.importance() > $1.1.importance() }
            .dropFirst(offset)
            .prefix(limit)
            .map(\.0)

        // The list endpoint omits summaries and policy areas, so enrich only the
        // bills we'll show with their own detail requests. Run them concurrently
        // and restore the ranked ordering afterward.
        let bills = await withTaskGroup(of: (Int, Bill?).self) { group in
            for (index, dto) in ranked.enumerated() {
                group.addTask { (index, await self.enriched(dto)) }
            }
            var collected: [(Int, Bill)] = []
            for await (index, bill) in group {
                if let bill { collected.append((index, bill)) }
            }
            return collected.sorted { $0.0 < $1.0 }.map(\.1)
        }

        return bills
    }

    /// Ceremonial bills (renaming a post office, designating a day, etc.) clutter
    /// the feed without being substantive legislation, so they're excluded outright.
    private static func isCeremonial(title: String?) -> Bool {
        guard let title = title?.trimmingCharacters(in: .whitespaces) else { return false }
        let lowercased = title.lowercased()
        return lowercased.hasPrefix("to designate the") || lowercased.hasPrefix("to name the")
    }

    /// Whether the latest action is a "gut and amend": a floor amendment swaps
    /// in substitute text (often with a new title) while the bill keeps its
    /// number, e.g. a Senate sanctions bill fast-tracked through an unrelated
    /// House vehicle. Congress.gov's clerks record this in the action text
    /// itself — "…with an amendment to the Title" or "…amendment in the nature
    /// of a substitute". When it fires, any CRS summary already on file almost
    /// certainly still describes the pre-amendment bill, so it shouldn't be
    /// shown as this bill's description.
    private static func isSubstituteAmendment(actionText: String?) -> Bool {
        guard let actionText else { return false }
        let lowercased = actionText.lowercased()
        return lowercased.contains("amendment to the title")
            || lowercased.contains("amendment in the nature of a substitute")
    }

    /// Enriches a list-level bill with its real plain-language summary and
    /// policy area, each of which lives behind a separate detail request. If
    /// either lookup fails the base bill (latest-action text, no topics) stands.
    private func enriched(_ dto: BillDTO) async -> Bill? {
        guard let base = Bill(dto: dto) else { return nil }
        guard let congress = dto.congress, let type = dto.type, let number = dto.number else {
            return base
        }
        let path = "bill/\(congress)/\(type.lowercased())/\(number)"

        // A CRS summary published before a gut-and-amend describes a different
        // bill in substance; surface it (and the title it went with) as the
        // bill's prior version rather than showing it as the current description.
        if Self.isSubstituteAmendment(actionText: dto.latestAction?.text) {
            return await priorVersion(of: base, currentTitle: dto.title ?? base.title, path: path)
        }

        async let summary = latestSummaryText(path: path)
        async let policyArea = policyAreaName(path: path)

        let rawSummary = await summary
        return base.withDetails(
            summary: rawSummary.map { Self.cleanedSummary($0, title: dto.title) },
            acronymExpansion: rawSummary.flatMap {
                Self.acronymExpansion(fromSummary: $0, shortTitle: base.displayName)
            },
            topics: (await policyArea).map { [$0] } ?? []
        )
    }

    /// Fills in a gut-and-amended bill's prior title and, when CRS had
    /// published one, its prior summary — the name and description it carried
    /// immediately before the floor amendment swapped in unrelated text.
    private func priorVersion(of base: Bill, currentTitle: String, path: String) async -> Bill {
        async let previousTitle = previousDisplayTitle(currentTitle: currentTitle, path: path)
        async let priorSummary = latestSummaryText(path: path)

        let resolvedTitle = await previousTitle
        return base.withDetails(
            summary: nil,
            previousTitle: resolvedTitle,
            previousSummary: (await priorSummary).map { Self.cleanedSummary($0, title: resolvedTitle) },
            topics: []
        )
    }

    /// Resolves the bill's title as it read just before a gut-and-amend, from
    /// Congress.gov's full title history. Only short titles are considered —
    /// the "Official Title…" entries read like statutory text, not a name a
    /// user would recognize — and among the titles tied to the version right
    /// before the current one, the longest is preferred over any bare acronym
    /// alongside it (e.g. "Supporting Early-childhood Educators' Deductions
    /// Act" over "SEED Act"), matching how the bill's own `title` field read
    /// before the swap. Returns `nil` when no prior short title is found.
    private func previousDisplayTitle(currentTitle: String, path: String) async -> String? {
        guard let response = try? await getJSON(BillTitlesResponse.self, path: "\(path)/titles") else {
            return nil
        }
        let priorShortTitles = response.titles.filter { dto in
            guard let title = dto.title, let type = dto.titleType else { return false }
            return type.hasPrefix("Short Title")
                && title.localizedCaseInsensitiveCompare(currentTitle) != .orderedSame
        }
        guard let mostRecentDate = priorShortTitles.compactMap(\.updateDate).max() else {
            return nil
        }
        return priorShortTitles
            .filter { $0.updateDate == mostRecentDate }
            .compactMap(\.title)
            .max { $0.count < $1.count }
    }

    /// Tidies a CRS summary for display by stripping content the feed already
    /// shows elsewhere: a leading title block (CRS opens each summary with the
    /// bill's title — sometimes "<long title> or the <short title>" — on its
    /// own line) and the boilerplate "This bill" opener.
    private static func cleanedSummary(_ summary: String, title: String?) -> String {
        var paragraphs = summary
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // Drop the leading title line. Removing the whole paragraph is cleaner
        // than excising just the title string, which would leave behind the
        // "or the …" scaffolding and a dangling comma.
        if paragraphs.count > 1, isTitleLine(paragraphs[0], title: title) {
            paragraphs.removeFirst()
        }

        var text = paragraphs.joined(separator: "\n\n")

        // Fallback for summaries that inline the title in the opening sentence
        // rather than on a separate line.
        if let title, !title.isEmpty, text.hasPrefix(title) {
            text = String(text.dropFirst(title.count))
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,–—-\n"))
        }

        // Drop the boilerplate "This bill" opener.
        if text.hasPrefix("This bill") {
            text = String(text.dropFirst("This bill".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // Re-capitalize the new leading word so the summary reads cleanly.
            text = text.prefix(1).uppercased() + text.dropFirst()
        }

        return text
    }

    /// Extracts the full title an acronym-named bill stands for, drawn from the
    /// title line that opens its CRS summary. CRS writes these as
    /// "<full title> or the <short title>" (e.g. "Secure Auction For Energy
    /// Reserves Act of 2023 or the SAFER Act of 2023"); when the short title is
    /// an acronym, the full title is worth surfacing as a subtitle. Returns nil
    /// when the bill isn't acronym-named or no expansion is present.
    static func acronymExpansion(fromSummary summary: String, shortTitle: String) -> String? {
        // Only bills whose name carries an acronym get an expansion.
        guard titleContainsAcronym(shortTitle) else { return nil }

        // The expansion lives in the summary's opening title line.
        guard let titleLine = summary
            .components(separatedBy: "\n\n")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !titleLine.isEmpty else { return nil }

        // CRS joins the full and short titles with "or the"; split on the last
        // occurrence in case the full title itself contains the phrase.
        guard let separator = titleLine.range(
            of: " or the ", options: [.backwards, .caseInsensitive]
        ) else { return nil }

        let expansion = String(titleLine[..<separator.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Guard against degenerate lines that just echo the short title.
        guard !expansion.isEmpty,
              expansion.localizedCaseInsensitiveCompare(shortTitle) != .orderedSame else {
            return nil
        }
        return expansion
    }

    /// Whether a title carries an acronym — a run of two or more uppercase
    /// letters (e.g. "SAFER", "KIDS") that a full title would expand. Generic
    /// suffix words like "Act" are mixed-case and don't qualify.
    private static func titleContainsAcronym(_ title: String) -> Bool {
        let words = title.split { !$0.isLetter && !$0.isNumber }
        return words.contains { word in
            let letters = word.filter { $0.isLetter }
            return letters.count >= 2 && letters.allSatisfy { $0.isUppercase }
        }
    }

    /// Whether a paragraph is a CRS title line — the bill's title sitting on
    /// its own, rather than substantive summary text. Used to strip the
    /// redundant title block that opens most summaries.
    private static func isTitleLine(_ paragraph: String, title: String?) -> Bool {
        // Title lines are short; real summary paragraphs run much longer.
        guard paragraph.count <= 200 else { return false }

        // The strongest signal: the line contains the bill's known title.
        if let title, !title.isEmpty,
           paragraph.localizedCaseInsensitiveContains(title) {
            return true
        }

        // No title to match against: treat a short opening line that names an
        // Act/Resolution, doesn't start a sentence, and isn't punctuated like
        // prose as a title block.
        let namesMeasure = paragraph.range(
            of: "\\b(Act|Resolution)\\b", options: .regularExpression
        ) != nil
        let startsSentence = paragraph.hasPrefix("This ") || paragraph.hasPrefix("To ")
        return namesMeasure && !startsSentence && !paragraph.hasSuffix(".")
    }

    /// Fetches the most recent CRS summary for a bill and reduces its HTML to
    /// plain text. Returns nil when the bill has no summary yet.
    private func latestSummaryText(path: String) async -> String? {
        guard let response = try? await getJSON(SummariesResponse.self, path: "\(path)/summaries"),
              let html = response.summaries
                .filter({ $0.text?.isEmpty == false })
                .max(by: { ($0.updateDate ?? "") < ($1.updateDate ?? "") })?
                .text else {
            return nil
        }
        let text = Self.plainText(fromHTML: html)
        return text.isEmpty ? nil : text
    }

    /// Fetches a bill's broad policy area (e.g. "Health", "Taxation").
    private func policyAreaName(path: String) async -> String? {
        guard let response = try? await getJSON(BillDetailResponse.self, path: path),
              let name = response.bill.policyArea?.name, !name.isEmpty else {
            return nil
        }
        return name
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

    /// Strips HTML tags and decodes common entities from a CRS summary, leaving
    /// readable plain text for the feed and detail screens. Block-level
    /// boundaries (`<p>`, `<br>`, list items) are preserved as paragraph breaks
    /// so sentences in separate paragraphs don't run together.
    private static func plainText(fromHTML html: String) -> String {
        var text = html

        // Turn block-level tags into paragraph breaks before stripping the
        // rest. CRS summaries wrap each paragraph in <p> and sometimes
        // enumerate provisions with <ul>/<li>; without this, adjacent
        // sentences across a "</p><p>" boundary collapse into one another.
        let breakTags = "p|br|li|ul|ol|div|tr|h[1-6]|blockquote"
        text = text.replacingOccurrences(
            of: "</?(?:\(breakTags))[^>]*>",
            with: "\n\n",
            options: [.regularExpression, .caseInsensitive]
        )

        // Strip every remaining (inline) tag.
        text = text.replacingOccurrences(
            of: "<[^>]+>", with: "", options: .regularExpression
        )

        let entities = [
            "&amp;": "&", "&lt;": "<", "&gt;": ">",
            "&quot;": "\"", "&#39;": "'", "&nbsp;": " ",
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }

        // Collapse horizontal whitespace, tidy the space around the line
        // breaks we inserted, then squeeze runs of blank lines down to a
        // single paragraph break.
        let normalized = text
            .replacingOccurrences(of: "[^\\S\\n]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " *\\n *", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "\\n{2,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return rejoiningSplitSentences(normalized)
    }

    /// Folds back paragraph breaks that the block-tag conversion introduced
    /// mid-sentence. CRS summaries often enumerate a provision as a lead-in
    /// clause followed by `<li>`/`<p>` items — "…the task force must" /
    /// "coordinate with…" / "develop…" — which turns the lead-in into a
    /// paragraph with no terminal punctuation followed by lowercase-leading
    /// fragments. A break like that isn't a real paragraph, so merge each
    /// lowercase-leading paragraph into the previous one whenever that one
    /// doesn't already end a sentence.
    private static func rejoiningSplitSentences(_ text: String) -> String {
        var merged: [String] = []
        for paragraph in text.components(separatedBy: "\n\n") {
            if let previous = merged.last,
               let firstChar = paragraph.first, firstChar.isLowercase,
               let lastChar = previous.last, !".!?".contains(lastChar) {
                merged[merged.count - 1] = "\(previous) \(paragraph)"
            } else {
                merged.append(paragraph)
            }
        }
        return merged.joined(separator: "\n\n")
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
