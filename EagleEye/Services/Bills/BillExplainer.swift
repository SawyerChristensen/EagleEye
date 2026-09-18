//
//  BillExplainer.swift
//  EagleEye
//
//  Turns a bill's official CRS summary into a short plain-language explainer
//  using Apple's on-device language model (FoundationModels, iOS 26+). Nothing
//  leaves the phone and there's no server or API key behind it, so the feature
//  simply doesn't appear on devices or OS versions without the model.
//
//  The model is only ever asked to *restate the supplied summary* — never to
//  add background, predict effects, or argue for or against — and every result
//  is labeled as machine-generated. Explainers are cached per bill so reopening
//  one is instant and doesn't re-run the model.
//

import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// The plain-language restatement of one bill.
struct BillExplanation: Codable, Hashable {
    /// Two or three everyday-language sentences on what the bill does.
    let inShort: String
    /// The bill's main provisions, one short sentence each.
    let keyPoints: [String]
    /// The people, businesses, or agencies the bill's text applies to.
    let whoItAffects: [String]
}

enum BillExplainerError: Error {
    /// No on-device model on this device / OS, or it's switched off.
    case unavailable
    /// The bill has no summary text to work from yet.
    case nothingToExplain
    /// The model replied, but not in a shape `BillExplainer.parse` could read.
    case unreadableResponse
}

enum BillExplainer {
    /// The most summary text handed to the model. The on-device model has a
    /// small context window; past this the tail is dropped rather than failing.
    static let maxSummaryCharacters = 6_000

    /// Whether an explainer can be generated right now. False on iOS < 26,
    /// unsupported hardware, Apple Intelligence off, or an unsupported language.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard case .available = model.availability else { return false }
            return model.supportsLocale(Locale.current)
        }
        #endif
        return false
    }

    /// Whether `bill` has enough official text to restate. Congress.gov serves
    /// a one-line placeholder until CRS publishes a real summary; restating
    /// that would just be padding.
    static func canExplain(_ bill: Bill) -> Bool {
        bill.summary.trimmingCharacters(in: .whitespacesAndNewlines).count >= 200
    }

    /// The model's standing instructions: restate, don't editorialize.
    static let instructions = """
        You rewrite official summaries of U.S. congressional bills in plain, everyday language \
        for a general reader. Use only facts stated in the summary you are given. Do not add \
        background, history, predictions, or outside knowledge. Do not argue for or against \
        the bill, and do not describe it with loaded or partisan words. Avoid legal jargon; \
        when a legal term is unavoidable, explain it in a few words. Keep every sentence short.
        """

    /// The per-bill prompt. The reply language follows the device so the
    /// explainer matches the rest of the app; the three section markers stay
    /// fixed English tokens so `parse(_:)` can find them in any language.
    static func prompt(for bill: Bill, locale: Locale = .current) -> String {
        let summary = String(
            bill.summary
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(maxSummaryCharacters)
        )
        let language = locale.language.languageCode
            .flatMap { Locale(identifier: "en").localizedString(forLanguageCode: $0.identifier) }
            ?? "English"
        return """
            Bill title: \(bill.displayName)

            Official summary:
            \(summary)

            Explain this bill in \(language), using exactly this layout and keeping the three \
            capitalized markers exactly as written:

            SUMMARY: two or three short plain-language sentences saying what the bill does.
            POINTS:
            - two to five main provisions, one short sentence each
            AFFECTS:
            - one to four groups of people, businesses, or agencies the bill applies to, a few words each
            """
    }

    /// Generates (or returns the cached) explainer for `bill`.
    static func explain(_ bill: Bill) async throws -> BillExplanation {
        guard canExplain(bill) else { throw BillExplainerError.nothingToExplain }
        if let cached = BillExplanationCache.explanation(for: bill) { return cached }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            // Restating an official summary is a content *transformation*, so the
            // permissive guardrails apply: the default set refuses outright on
            // bills whose subject matter is itself sensitive (assault, weapons,
            // drugs…), which is a large share of real legislation. Permissive
            // mode only covers plain-string output — hence the text layout and
            // `parse(_:)` below instead of guided generation.
            let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
            let session = LanguageModelSession(model: model, instructions: instructions)
            let response = try await session.respond(
                to: prompt(for: bill),
                options: GenerationOptions(temperature: 0.2)
            )
            guard let explanation = parse(response.content) else {
                throw BillExplainerError.unreadableResponse
            }
            BillExplanationCache.store(explanation, for: bill)
            return explanation
        }
        #endif
        throw BillExplainerError.unavailable
    }

    /// Reads the model's `SUMMARY:` / `POINTS:` / `AFFECTS:` layout back into an
    /// explanation. Lenient about bullets, numbering, bold markers, and marker
    /// casing; `nil` only when there's no summary sentence to show at all.
    static func parse(_ text: String) -> BillExplanation? {
        enum Section { case summary, points, affects }
        var section: Section?
        var summaryLines: [String] = []
        var points: [String] = []
        var affects: [String] = []

        for rawLine in text.components(separatedBy: .newlines) {
            var line = rawLine
                .replacingOccurrences(of: "**", with: "")
                .trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            let upper = line.uppercased()
            let markers: [(String, Section)] = [("SUMMARY:", .summary), ("POINTS:", .points), ("AFFECTS:", .affects)]
            if let (marker, matched) = markers.first(where: { upper.hasPrefix($0.0) }) {
                section = matched
                line = String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
                guard !line.isEmpty else { continue }
            }

            // Strip a leading bullet or "1." / "2)" list number.
            line = line.replacingOccurrences(
                of: #"^(?:[-•*–]|\d+[.)])\s*"#, with: "", options: .regularExpression
            )
            guard !line.isEmpty else { continue }

            switch section {
            case .summary: summaryLines.append(line)
            case .points: points.append(line)
            case .affects: affects.append(line)
            case nil:
                // Text before any marker: treat it as the summary rather than
                // discarding a reply that skipped the first marker.
                summaryLines.append(line)
            }
        }

        let inShort = summaryLines.joined(separator: " ")
        guard !inShort.isEmpty else { return nil }
        return BillExplanation(inShort: inShort, keyPoints: clean(points), whoItAffects: clean(affects, limit: 4))
    }

    /// Trims, drops empties and exact repeats, and caps list length.
    static func clean(_ items: [String], limit: Int = 5) -> [String] {
        var seen = Set<String>()
        return items
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
            .prefix(limit)
            .map { $0 }
    }
}

// MARK: - Cache

/// Explainers keyed by bill *and* by the summary text they were made from, so a
/// revised CRS summary (or a gut-and-amend) regenerates instead of going stale.
enum BillExplanationCache {
    private static let storageKey = "billExplanations.v1"
    /// Oldest entries are evicted past this many bills.
    private static let capacity = 60

    private struct Entry: Codable {
        let explanation: BillExplanation
        let summaryFingerprint: Int
        let language: String
        let savedAt: Date
    }

    private static func cacheKey(for bill: Bill) -> String? { bill.stableKey }

    private static func fingerprint(of bill: Bill) -> Int {
        // A stable (non-randomized) hash; `hashValue` changes every launch.
        bill.summary.unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
    }

    private static var currentLanguage: String {
        Locale.current.language.languageCode?.identifier ?? "en"
    }

    static func explanation(for bill: Bill, defaults: UserDefaults = .standard) -> BillExplanation? {
        guard let key = cacheKey(for: bill), let entry = load(defaults)[key],
              entry.summaryFingerprint == fingerprint(of: bill),
              entry.language == currentLanguage else { return nil }
        return entry.explanation
    }

    static func store(_ explanation: BillExplanation, for bill: Bill, defaults: UserDefaults = .standard) {
        guard let key = cacheKey(for: bill) else { return }
        var entries = load(defaults)
        entries[key] = Entry(
            explanation: explanation,
            summaryFingerprint: fingerprint(of: bill),
            language: currentLanguage,
            savedAt: Date()
        )
        if entries.count > capacity {
            let overflow = entries.sorted { $0.value.savedAt < $1.value.savedAt }
                .prefix(entries.count - capacity)
            for (staleKey, _) in overflow { entries.removeValue(forKey: staleKey) }
        }
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private static func load(_ defaults: UserDefaults) -> [String: Entry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return decoded
    }
}
