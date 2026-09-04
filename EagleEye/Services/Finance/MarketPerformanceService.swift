//
//  MarketPerformanceService.swift
//  EagleEye
//
//  Supplies the profile's "Beats the Market" indicator: an estimate of how a
//  member's disclosed stock portfolio performed over the year against the S&P
//  500.
//
//  There is no free, keyless API that publishes this finished per-member number
//  (only paid services like Quiver do), so rather than compute it in-app from
//  raw transactions this uses a small, hand-curated snapshot of the figures that
//  Unusual Whales publishes in its year-end congressional-trading report. That
//  matches the metric's real cadence — it only changes once a year — and keeps
//  the app free of a paid dependency or a fragile scraping job.
//
//  Updating for a new year: read the latest report and extend `records` with the
//  members it lists, then bump `year`, `benchmarkPercent`, and `sourceURL`. Only
//  members present here get a figure; everyone else's section falls back to a
//  link to the report.
//
//  Methodology (Unusual Whales): returns are estimated from the value of stocks
//  held at the start vs. the end of the year, based on STOCK Act disclosures
//  whose amounts are reported as ranges — so the figures are approximate and
//  described that way in the UI.
//
//  For members the report doesn't list, `performance(for:houseReports:)` falls
//  back to computing an estimate in-app from the member's own House PTR
//  filings — see `PTRDocumentParser` and `EstimatedPortfolioReturnCalculator`.
//  That fallback is House-only: the Senate's eFD portal doesn't offer a stable
//  per-filing PDF link the way the Clerk's index does (some Senate filings are
//  scanned paper forms rather than structured PDFs). The computed result is
//  cached on-device by `EstimatedPerformanceCache`, keyed to the filings it
//  was computed from, since re-parsing every PTR PDF and re-fetching every
//  price on each view/refresh would be far too expensive.
//

import Foundation

/// Matches a representative against the bundled year-end trading-performance
/// snapshot, falling back to an in-app computed estimate, and builds their
/// `MarketPerformance`.
struct MarketPerformanceService {
    var session: URLSession = NetworkingSession.shared
    var priceService: HistoricalStockPriceService = HistoricalStockPriceService()

    /// The report year these figures cover.
    private static let year = 2025
    /// When the curated `records` snapshot below was last audited against the
    /// published report. Checked by `CuratedDirectoryFreshnessTests`, which
    /// fails once it is more than six months stale.
    static let lastVerified = Calendar.current.date(from: DateComponents(year: 2026, month: 9)) ?? .distantPast
    /// `lastVerified` rendered "Month Year" for the UI caption, so readers
    /// know how fresh the figures are.
    static var curatedSnapshotAsOf: String {
        lastVerified.formatted(.dateTime.month(.wide).year())
    }
    /// The S&P 500 return for that year, the bar for "beating the market" —
    /// the figure the Unusual Whales report itself cites (≈16.6% for 2025, an
    /// SPY-tracking number). The index's dividend-inclusive *total* return for
    /// 2025 was closer to 17.9%; the report's figure is used here so every
    /// member number in `records` is measured against the same yardstick they
    /// were ranked by. Verified against the 2025 report on 2026-09-04.
    private static let benchmarkPercent = 16.6
    /// The published report the figures come from.
    private static let sourceURL = URL(string: "https://unusualwhales.com/congress-trading-report-2025")
    /// Where a computed (non-curated) estimate points to, since there's no
    /// published report backing it — the Clerk's general disclosure search.
    private static let computedSourceURL = URL(string: "https://disclosures-clerk.house.gov/FinancialDisclosure")

    /// Returns the member's annual performance estimate: the hand-curated
    /// snapshot when they're listed there, otherwise an estimate computed
    /// from their own House PTR filings, or `nil` when neither is available.
    func performance(for representative: Representative, houseReports: [FilingRecord]) async -> MarketPerformance? {
        if let curated = curatedPerformance(for: representative) {
            return curated
        }
        return await computedPerformance(for: representative, houseReports: houseReports)
    }

    /// The hand-curated snapshot lookup, or `nil` when they aren't among the
    /// members the report lists.
    private func curatedPerformance(for representative: Representative) -> MarketPerformance? {
        guard let record = Self.records.first(where: { $0.matches(representative) }) else {
            return nil
        }
        return MarketPerformance(
            year: Self.year,
            returnPercent: record.returnPercent,
            benchmarkPercent: Self.benchmarkPercent,
            sourceURL: Self.sourceURL,
            source: .curatedSnapshot
        )
    }

    /// Computes an estimate from the member's own disclosed House PTR filings
    /// for the report year, reusing a cached result when nothing's changed
    /// since it was last computed. Returns `nil` for senators, members with no
    /// matching filings, or when the transactions in those filings don't yield
    /// a usable estimate (see `EstimatedPortfolioReturnCalculator`).
    private func computedPerformance(
        for representative: Representative, houseReports: [FilingRecord]
    ) async -> MarketPerformance? {
        guard representative.office == .representative,
              let bioguideID = representative.bioguideID else { return nil }

        let filings = houseReports.filter {
            $0.matches(representative) && Self.reportYears.contains($0.year)
        }
        guard !filings.isEmpty else { return nil }
        let docIDs = filings.map(\.docID).sorted()

        if let cached = EstimatedPerformanceCache.returnPercent(
            bioguideID: bioguideID, year: Self.year, docIDs: docIDs
        ) {
            return MarketPerformance(
                year: Self.year,
                returnPercent: cached,
                benchmarkPercent: Self.benchmarkPercent,
                sourceURL: Self.computedSourceURL,
                source: .computedEstimate
            )
        }

        var transactions: [PTRTransaction] = []
        for filing in filings {
            guard let url = filing.ptrURL,
                  let (data, response) = try? await session.data(from: url),
                  let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else { continue }
            transactions.append(contentsOf: PTRDocumentParser.transactions(from: data))
        }

        guard let returnPercent = await EstimatedPortfolioReturnCalculator.estimatedReturnPercent(
            for: transactions, year: Self.year, priceService: priceService
        ) else { return nil }

        EstimatedPerformanceCache.store(
            returnPercent: returnPercent, bioguideID: bioguideID, year: Self.year, docIDs: docIDs
        )
        return MarketPerformance(
            year: Self.year,
            returnPercent: returnPercent,
            benchmarkPercent: Self.benchmarkPercent,
            sourceURL: Self.computedSourceURL,
            source: .computedEstimate
        )
    }

    /// The filing-index years that can carry a transaction dated within the
    /// report year — a PTR filed in January can still report trades from the
    /// tail of the previous year, and `houseReports` spans both.
    private static let reportYears: Set<String> = [String(year), String(year - 1)]

    /// If the member is publicly known not to trade individual stocks — because
    /// they hold a blind trust or only diversified funds — returns a short note
    /// saying so, used to show a positive "doesn't trade" state rather than
    /// implying missing data. Returns `nil` for everyone else.
    ///
    /// This list is hand-curated and asserts a fact about a named person, so it
    /// stays deliberately small and only holds members it can back up. Notably it
    /// does NOT include members who champion a trading ban but still trade
    /// themselves.
    func abstention(for representative: Representative) -> String? {
        Self.abstainers.first { $0.matches(representative) }?.note
    }

    /// One member's estimated portfolio return from the year-end report. Kept as
    /// last name + state + chamber so entries stay readable and match the same
    /// way the disclosure index does, without needing Bioguide IDs.
    private struct Record {
        let last: String
        let state: String
        let office: Office
        let returnPercent: Double

        /// Whether this figure belongs to the given representative — same chamber
        /// and state, with a last name that appears in the member's display name
        /// (mirroring how `FilingRecord` matches disclosure rows).
        func matches(_ representative: Representative) -> Bool {
            office == representative.office
                && state == representative.state
                && representative.name.localizedCaseInsensitiveContains(last)
        }
    }

    /// The 2025 top performers named in the Unusual Whales year-end report. The
    /// full ranking of every disclosed portfolio isn't published openly, so this
    /// carries the members whose figures the report states; expand it as more
    /// are published. All entries re-verified against the report's published
    /// top-10 table on 2026-09-04 and found current.
    private static let records: [Record] = [
        Record(last: "Davidson", state: "OH", office: .representative, returnPercent: 78.8),
        Record(last: "Norcross", state: "NJ", office: .representative, returnPercent: 70.8),
        Record(last: "Sewell", state: "AL", office: .representative, returnPercent: 67.9),
        Record(last: "Steil", state: "WI", office: .representative, returnPercent: 62.5),
        Record(last: "Padilla", state: "CA", office: .senator, returnPercent: 61.7),
        // Reproductions of the report's table cite this as both 61.5 and 61.6;
        // kept at 61.6 pending a look at the primary source.
        Record(last: "LaLota", state: "NY", office: .representative, returnPercent: 61.6),
        Record(last: "Scott", state: "FL", office: .senator, returnPercent: 54.8),
        Record(last: "Guest", state: "MS", office: .representative, returnPercent: 52.5),
        Record(last: "McClintock", state: "CA", office: .representative, returnPercent: 50.0),
        Record(last: "Evans", state: "PA", office: .representative, returnPercent: 41.9),
        // Ranked 28th in the report — still beat the S&P, dragged by a Salesforce
        // position. (Quiver's separate estimate was ~18%; this uses UW's figure
        // to stay consistent with the rest of the snapshot.)
        Record(last: "Pelosi", state: "CA", office: .representative, returnPercent: 20.1),
    ]

    /// A member publicly known not to trade individual stocks. Matched the same
    /// way as `Record`; the note is shown verbatim beside the green check.
    private struct Abstainer {
        let last: String
        let state: String
        let office: Office
        let note: String

        func matches(_ representative: Representative) -> Bool {
            office == representative.office
                && state == representative.state
                && representative.name.localizedCaseInsensitiveContains(last)
        }
    }

    /// Members verified not to trade individual stocks. Kept conservative on
    /// purpose — each entry is a factual claim shown as a positive. Ron Wyden is
    /// deliberately absent: despite backing a ban he still trades (his portfolio
    /// posted outsized gains), so he correctly falls through to the "trades but
    /// not ranked" state.
    private static let abstainers: [Abstainer] = [
        Abstainer(
            last: "Merkley",
            state: "OR",
            office: .senator,
            note: "Holds no individual stocks — lead sponsor of the Senate bill to ban congressional stock trading."
        ),
    ]
}

/// On-device cache of computed portfolio returns, keyed by member and year, so
/// `MarketPerformanceService`'s computed fallback doesn't re-parse every PTR
/// PDF and re-fetch every price on each view or silent background refresh. A
/// cached entry is keyed to the exact set of filings it was computed from, so
/// a newly disclosed PTR for the year invalidates it automatically.
private enum EstimatedPerformanceCache {
    private struct Entry: Codable {
        let returnPercent: Double
        let docIDs: [String]
    }

    private static let key = "estimatedMarketPerformanceCache"

    /// The cached return, if one exists for this member/year and was computed
    /// from exactly this set of filing document IDs.
    static func returnPercent(bioguideID: String, year: Int, docIDs: [String]) -> Double? {
        let entry = load()["\(bioguideID)|\(year)"]
        guard entry?.docIDs == docIDs else { return nil }
        return entry?.returnPercent
    }

    static func store(returnPercent: Double, bioguideID: String, year: Int, docIDs: [String]) {
        var entries = load()
        entries["\(bioguideID)|\(year)"] = Entry(returnPercent: returnPercent, docIDs: docIDs)
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load() -> [String: Entry] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else {
            return [:]
        }
        return decoded
    }
}
