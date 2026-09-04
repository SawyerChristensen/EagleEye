//
//  MarketPerformanceServiceTests.swift
//  EagleEyeTests
//
//  Guards the hand-curated year-end trading-performance snapshot in
//  `MarketPerformanceService` — the source of the profile's "Beats the
//  Market" indicator. There is no live feed behind it, so these pin the
//  parts that can drift without anyone noticing:
//
//  * the curated lookup matches on chamber + state + last-name-in-full-name,
//    the same way the disclosure index does, and nothing else slips through;
//  * a matched member carries the report year, the report's S&P benchmark
//    (16.6% for 2025 — see the note on `benchmarkPercent`), the record's own
//    return, and a link back to the published report;
//  * `beatsMarket` / `marginPercent` are measured strictly against that
//    benchmark;
//  * the "doesn't trade individual stocks" abstainer list stays conservative
//    and case-insensitive.
//
//  The priced computed-estimate fallback needs the network, so it is left to
//  `EstimatedPortfolioReturnCalculatorTests` / integration testing; every
//  case here passes an empty `houseReports` so the service never reaches it.
//

import Testing
import Foundation
@testable import Politica

struct MarketPerformanceServiceTests {

    // MARK: - Builders

    private func representative(
        _ name: String,
        office: Office = .representative,
        state: String,
        bioguideID: String? = "TEST"
    ) -> Representative {
        Representative(
            name: name,
            party: .democrat,
            office: office,
            state: state,
            bioguideID: bioguideID,
            officeLatitude: 0,
            officeLongitude: 0
        )
    }

    private let service = MarketPerformanceService()

    // MARK: - Curated snapshot lookup

    @Test func curatedSnapshotResolvesForAListedRepresentative() async {
        let davidson = representative("Warren Davidson", state: "OH")
        let performance = await service.performance(for: davidson, houseReports: [])

        #expect(performance?.source == .curatedSnapshot)
        #expect(performance?.year == 2025)
        #expect(performance?.returnPercent == 78.8)
        #expect(performance?.benchmarkPercent == 16.6)
        #expect(performance?.sourceURL?.host == "unusualwhales.com")
    }

    @Test func curatedSnapshotResolvesForAListedSenator() async {
        let padilla = representative("Alex Padilla", office: .senator, state: "CA", bioguideID: nil)
        let performance = await service.performance(for: padilla, houseReports: [])

        #expect(performance?.source == .curatedSnapshot)
        #expect(performance?.returnPercent == 61.7)
    }

    @Test func curatedLookupMatchesLastNameInsideTheFullDisplayName() async {
        // The record's `last` is "Pelosi"; the member's name is "Nancy Pelosi".
        let pelosi = representative("Nancy Pelosi", state: "CA")
        let performance = await service.performance(for: pelosi, houseReports: [])

        #expect(performance?.returnPercent == 20.1)
        // 20.1 vs the 16.6 benchmark — still beat the market, but narrowly.
        #expect(performance?.beatsMarket == true)
        #expect(performance?.marginPercent == 20.1 - 16.6)
    }

    @Test func curatedMatchRequiresTheSameChamber() async {
        // "Davidson / OH" is a House record; a senator of the same name and
        // state must not inherit it, and with no filings falls through to nil.
        let senatorDavidson = representative(
            "Warren Davidson", office: .senator, state: "OH", bioguideID: nil
        )
        let performance = await service.performance(for: senatorDavidson, houseReports: [])
        #expect(performance == nil)
    }

    @Test func curatedMatchRequiresTheSameState() async {
        let wrongState = representative("Warren Davidson", state: "CA")
        let performance = await service.performance(for: wrongState, houseReports: [])
        #expect(performance == nil)
    }

    @Test func unlistedMemberWithNoFilingsGetsNoPerformance() async {
        let unknown = representative("Jane Q. Public", state: "TX")
        let performance = await service.performance(for: unknown, houseReports: [])
        #expect(performance == nil)
    }

    // MARK: - beatsMarket / marginPercent boundary

    @Test func beatsMarketIsStrictlyAboveTheBenchmark() {
        let onTheLine = MarketPerformance(
            year: 2025, returnPercent: 16.6, benchmarkPercent: 16.6,
            sourceURL: nil, source: .curatedSnapshot
        )
        #expect(onTheLine.beatsMarket == false)
        #expect(onTheLine.marginPercent == 0)

        let justAbove = MarketPerformance(
            year: 2025, returnPercent: 16.7, benchmarkPercent: 16.6,
            sourceURL: nil, source: .curatedSnapshot
        )
        #expect(justAbove.beatsMarket == true)

        let below = MarketPerformance(
            year: 2025, returnPercent: 10, benchmarkPercent: 16.6,
            sourceURL: nil, source: .curatedSnapshot
        )
        #expect(below.beatsMarket == false)
        #expect(below.marginPercent == 10 - 16.6)
    }

    // MARK: - Abstainers

    @Test func abstentionNoteIsReturnedForAKnownNonTrader() {
        let merkley = representative("Jeff Merkley", office: .senator, state: "OR", bioguideID: nil)
        let note = service.abstention(for: merkley)
        #expect(note?.isEmpty == false)
        #expect(note?.contains("no individual stocks") == true)
    }

    @Test func abstentionIsNilForMembersNotOnTheList() {
        let davidson = representative("Warren Davidson", state: "OH")
        #expect(service.abstention(for: davidson) == nil)
    }

    @Test func abstentionMatchRespectsChamberAndState() {
        // Merkley is a senator from OR; a representative of the same name, or a
        // senator from another state, must not pick up the note.
        let houseMerkley = representative("Jeff Merkley", state: "OR")
        #expect(service.abstention(for: houseMerkley) == nil)

        let wrongState = representative(
            "Jeff Merkley", office: .senator, state: "WA", bioguideID: nil
        )
        #expect(service.abstention(for: wrongState) == nil)
    }

    // MARK: - Freshness stamp

    @Test func lastVerifiedStampIsPresentAndNotInTheFuture() {
        #expect(MarketPerformanceService.lastVerified <= Date())
        #expect(!MarketPerformanceService.curatedSnapshotAsOf.isEmpty)
    }
}
