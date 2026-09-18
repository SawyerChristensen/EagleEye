//
//  BillExplainerTests.swift
//  EagleEyeTests
//
//  Covers the deterministic parts of the on-device bill explainer — the model
//  itself can't run under test, but everything around it can:
//
//    • `parse(_:)` reads the SUMMARY / POINTS / AFFECTS layout and tolerates
//      bullets, list numbers, bold markers, marker casing, inline marker text,
//      and a reply that skips the first marker; it's `nil` with no summary;
//    • `clean(_:)` trims, de-duplicates case-insensitively, and caps;
//    • `canExplain` refuses Congress.gov's one-line placeholder summaries;
//    • the prompt carries the title + summary, truncates an oversized summary,
//      and names the reply language from the locale;
//    • the cache round-trips, ignores bills without identifiers, and misses
//      once the bill's summary text changes.
//

import Testing
import Foundation
@testable import Politica

struct BillExplainerTests {

    private func bill(summary: String, number: String? = "307") -> Bill {
        Bill(title: "Prison Staff Safety Enhancement Act — S. 307", summary: summary, chamber: .senate, status: .enacted, latestActionDate: Date(), congress: number == nil ? nil : 119, billType: number == nil ? nil : "S", billNumber: number)
    }

    private let longSummary = String(repeating: "Establishes requirements for the Department of Justice. ", count: 8)

    // MARK: - parse

    @Test func parsesTheRequestedLayout() throws {
        let reply = """
            SUMMARY: The bill sets rules for prisons. It asks for national standards.
            POINTS:
            - DOJ must set national rules.
            - BOP must follow a report.
            AFFECTS:
            - Department of Justice
            - Bureau of Prisons
            """
        let parsed = try #require(BillExplainer.parse(reply))
        #expect(parsed.inShort == "The bill sets rules for prisons. It asks for national standards.")
        #expect(parsed.keyPoints == ["DOJ must set national rules.", "BOP must follow a report."])
        #expect(parsed.whoItAffects == ["Department of Justice", "Bureau of Prisons"])
    }

    @Test func toleratesBoldMarkersNumberingAndCasing() throws {
        let reply = """
            **Summary:**
            The bill funds rural clinics.

            **Points:**
            1. Adds $5 million a year.
            2) Runs through 2030.
            • Requires an annual report.
            **Affects:** Rural hospitals
            * Patients in rural areas
            """
        let parsed = try #require(BillExplainer.parse(reply))
        #expect(parsed.inShort == "The bill funds rural clinics.")
        #expect(parsed.keyPoints == ["Adds $5 million a year.", "Runs through 2030.", "Requires an annual report."])
        #expect(parsed.whoItAffects == ["Rural hospitals", "Patients in rural areas"])
    }

    @Test func textBeforeAnyMarkerCountsAsTheSummary() throws {
        let parsed = try #require(BillExplainer.parse("The bill renames a post office.\nPOINTS:\n- Renames one building."))
        #expect(parsed.inShort == "The bill renames a post office.")
        #expect(parsed.keyPoints == ["Renames one building."])
        #expect(parsed.whoItAffects.isEmpty)
    }

    @Test func noSummaryMeansNoExplanation() {
        #expect(BillExplainer.parse("") == nil)
        #expect(BillExplainer.parse("POINTS:\n- Only a point.") == nil)
    }

    // MARK: - clean

    @Test func cleanTrimsDeduplicatesAndCaps() {
        let cleaned = BillExplainer.clean(["  One ", "", "one", "Two", "Three", "Four", "Five", "Six"])
        #expect(cleaned == ["One", "Two", "Three", "Four", "Five"])
    }

    // MARK: - canExplain / prompt

    @Test func placeholderSummariesAreNotExplained() {
        #expect(!BillExplainer.canExplain(bill(summary: "A summary is in progress.")))
        #expect(BillExplainer.canExplain(bill(summary: longSummary)))
    }

    @Test func promptCarriesTitleSummaryAndLanguage() {
        let prompt = BillExplainer.prompt(for: bill(summary: longSummary), locale: Locale(identifier: "es_US"))
        #expect(prompt.contains("Prison Staff Safety Enhancement Act"))
        #expect(prompt.contains("Establishes requirements"))
        #expect(prompt.contains("in Spanish"))
        #expect(prompt.contains("SUMMARY:") && prompt.contains("POINTS:") && prompt.contains("AFFECTS:"))
    }

    @Test func oversizedSummaryIsTruncated() {
        let huge = String(repeating: "x", count: BillExplainer.maxSummaryCharacters * 2)
        let prompt = BillExplainer.prompt(for: bill(summary: huge))
        #expect(prompt.count < BillExplainer.maxSummaryCharacters + 1_000)
    }

    // MARK: - cache

    private func freshDefaults() -> UserDefaults {
        let name = "BillExplainerTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private let sample = BillExplanation(inShort: "Short.", keyPoints: ["A"], whoItAffects: ["B"])

    @Test func cacheRoundTrips() {
        let defaults = freshDefaults()
        let target = bill(summary: longSummary)
        #expect(BillExplanationCache.explanation(for: target, defaults: defaults) == nil)
        BillExplanationCache.store(sample, for: target, defaults: defaults)
        #expect(BillExplanationCache.explanation(for: target, defaults: defaults) == sample)
    }

    @Test func cacheMissesOnceTheSummaryChanges() {
        let defaults = freshDefaults()
        BillExplanationCache.store(sample, for: bill(summary: longSummary), defaults: defaults)
        let revised = bill(summary: longSummary + " Amended to add a reporting requirement.")
        #expect(BillExplanationCache.explanation(for: revised, defaults: defaults) == nil)
    }

    @Test func cacheIgnoresBillsWithoutIdentifiers() {
        let defaults = freshDefaults()
        let sampleBill = bill(summary: longSummary, number: nil)
        BillExplanationCache.store(sample, for: sampleBill, defaults: defaults)
        #expect(BillExplanationCache.explanation(for: sampleBill, defaults: defaults) == nil)
    }
}
