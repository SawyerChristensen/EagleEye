//
//  AlignmentCalculatorTests.swift
//  EagleEyeTests
//
//  Pins the "Votes Your Way" scoring (`AlignmentCalculator`) and the stance
//  persistence behind it (`StancesStore`):
//
//    • Support↔Yea and Oppose↔Nay agree, the crossed pairs disagree, and
//      Present / Did Not Vote never count for or against the member;
//    • a member's own `keyVotes` win over the cached tally, and the measure-type
//      casing ("hr" vs "HR") doesn't break the match;
//    • House members match a cached tally on Bioguide ID, senators on the
//      state+surname key, and neither matches the other chamber's tally;
//    • stances with no overlapping vote are left out rather than scored;
//    • the percentage rounds, is `nil` with nothing decided, and is flagged
//      preliminary under `minimumMeaningfulVotes`;
//    • `StancesStore` toggles, replaces, clears, and survives a reload.
//

import Testing
import Foundation
@testable import Politica

@MainActor
struct AlignmentCalculatorTests {

    // MARK: - Fixtures

    private func record(_ number: String, _ stance: BillStance, type: String = "HR", daysAgo: Double = 0) -> StanceRecord {
        StanceRecord(
            billKey: "119-\(type)-\(number)",
            stance: stance,
            billTitle: "Bill \(number)",
            congress: 119,
            billType: type,
            billNumber: number,
            date: Date(timeIntervalSinceNow: -daysAgo * 86_400)
        )
    }

    private func vote(_ number: String, _ position: VotePosition, type: String = "HR") -> VoteRecord {
        VoteRecord(billTitle: "Bill \(number)", position: position, date: Date(), question: "On Passage", congress: 119, type: type, number: number)
    }

    private func houseMember(votes: [VoteRecord] = []) -> Representative {
        Representative(name: "Suzanne Bonamici", party: .democrat, office: .representative, state: "Oregon", district: 1, bioguideID: "B001278", officeLatitude: 0, officeLongitude: 0, keyVotes: votes)
    }

    private func senator(votes: [VoteRecord] = []) -> Representative {
        Representative(name: "Ron Wyden", party: .democrat, office: .senator, state: "Oregon", bioguideID: "W000779", officeLatitude: 0, officeLongitude: 0, keyVotes: votes)
    }

    private func tally(_ chamber: Chamber, id: String, _ position: VotePosition) -> BillVoteTally {
        BillVoteTally(chamber: chamber, question: "On Passage", date: Date(), result: "Passed", memberVotes: [
            MemberVote(id: "SOMEONE_ELSE", name: "Other", party: .republican, state: "TX", position: .yea),
            MemberVote(id: id, name: "Match", party: .democrat, state: "OR", position: position),
        ])
    }

    private let noCache: (StanceRecord) -> BillVoteOutcome? = { _ in nil }

    // MARK: - Outcome mapping

    @Test func stanceAndPositionPairsMapToOutcomes() {
        #expect(AlignmentCalculator.outcome(stance: .support, position: .yea) == .agreed)
        #expect(AlignmentCalculator.outcome(stance: .oppose, position: .nay) == .agreed)
        #expect(AlignmentCalculator.outcome(stance: .support, position: .nay) == .disagreed)
        #expect(AlignmentCalculator.outcome(stance: .oppose, position: .yea) == .disagreed)
        #expect(AlignmentCalculator.outcome(stance: .support, position: .present) == .noPosition)
        #expect(AlignmentCalculator.outcome(stance: .oppose, position: .notVoting) == .noPosition)
    }

    // MARK: - Scoring from keyVotes

    @Test func scoresFromMemberKeyVotes() {
        let member = houseMember(votes: [vote("1", .yea), vote("2", .nay), vote("3", .yea), vote("4", .notVoting)])
        let stances = [record("1", .support), record("2", .support), record("3", .oppose), record("4", .support)]
        let score = AlignmentCalculator.score(for: member, stances: stances, cachedOutcome: noCache)

        #expect(score.comparisons.count == 4)
        #expect(score.agreed == 1)
        #expect(score.disagreed == 2)
        #expect(score.decided == 3)
        #expect(score.percent == 33)
        #expect(!score.isPreliminary)
    }

    @Test func measureTypeCasingDoesNotBreakTheMatch() {
        let member = houseMember(votes: [vote("7", .yea, type: "hr")])
        let score = AlignmentCalculator.score(for: member, stances: [record("7", .support, type: "HR")], cachedOutcome: noCache)
        #expect(score.agreed == 1)
    }

    @Test func stancesWithoutAnOverlappingVoteAreLeftOut() {
        let member = houseMember(votes: [vote("1", .yea)])
        let score = AlignmentCalculator.score(for: member, stances: [record("99", .support)], cachedOutcome: noCache)
        #expect(score.comparisons.isEmpty)
        #expect(score.percent == nil)
        #expect(score.isPreliminary)
    }

    @Test func onlyAbstentionsYieldNoPercent() {
        let member = houseMember(votes: [vote("1", .present)])
        let score = AlignmentCalculator.score(for: member, stances: [record("1", .support)], cachedOutcome: noCache)
        #expect(score.comparisons.count == 1)
        #expect(score.decided == 0)
        #expect(score.percent == nil)
    }

    @Test func comparisonsAreNewestStanceFirst() {
        let member = houseMember(votes: [vote("1", .yea), vote("2", .yea)])
        let stances = [record("1", .support, daysAgo: 5), record("2", .support, daysAgo: 1)]
        let score = AlignmentCalculator.score(for: member, stances: stances, cachedOutcome: noCache)
        #expect(score.comparisons.map(\.record.billNumber) == ["2", "1"])
    }

    // MARK: - Scoring from a cached tally

    @Test func houseMemberMatchesCachedTallyOnBioguideID() {
        let outcome = BillVoteOutcome.recorded([tally(.house, id: "B001278", .nay)])
        let score = AlignmentCalculator.score(for: houseMember(), stances: [record("5", .oppose)]) { _ in outcome }
        #expect(score.agreed == 1)
    }

    @Test func senatorMatchesCachedTallyOnStateSurnameKey() {
        let key = MemberVote.matchKey(state: "Oregon", lastName: "Wyden")
        let outcome = BillVoteOutcome.recorded([tally(.senate, id: key, .yea)])
        let score = AlignmentCalculator.score(for: senator(), stances: [record("5", .oppose, type: "S")]) { _ in outcome }
        #expect(score.disagreed == 1)
    }

    @Test func memberNeverMatchesTheOtherChambersTally() {
        // A Senate tally row that happens to carry the House member's ID must
        // not be read as that member's vote.
        let outcome = BillVoteOutcome.recorded([tally(.senate, id: "B001278", .yea)])
        #expect(AlignmentCalculator.position(of: houseMember(), in: outcome) == nil)
    }

    @Test func unrecordedAndUnavailableOutcomesGiveNoPosition() {
        #expect(AlignmentCalculator.position(of: houseMember(), in: .unrecorded(method: .voiceVote)) == nil)
        #expect(AlignmentCalculator.position(of: houseMember(), in: .unavailable) == nil)
    }

    /// The cached tally is the chamber's latest roll call, which can be a motion
    /// to table — where a Yea means the opposite of supporting the measure.
    @Test func proceduralTalliesAreNeverScored() {
        let tabling = BillVoteTally(chamber: .house, question: "On Motion to Table", date: Date(), result: "Passed", memberVotes: [
            MemberVote(id: "B001278", name: "Match", party: .democrat, state: "OR", position: .yea),
        ])
        #expect(AlignmentCalculator.position(of: houseMember(), in: .recorded([tabling])) == nil)

        let cloture = BillVoteTally(chamber: .senate, question: "On the Cloture Motion", date: Date(), result: "Agreed to", memberVotes: [
            MemberVote(id: MemberVote.matchKey(state: "Oregon", lastName: "Wyden"), name: "Match", party: .democrat, state: "OR", position: .yea),
        ])
        #expect(AlignmentCalculator.position(of: senator(), in: .recorded([cloture])) == nil)

        // …while the Senate's own passage wording is.
        let passage = BillVoteTally(chamber: .senate, question: "On the Joint Resolution (S.J.Res. 12)", date: Date(), result: "Passed", memberVotes: cloture.memberVotes)
        #expect(AlignmentCalculator.position(of: senator(), in: .recorded([passage])) == .yea)
    }

    @Test func keyVotesWinOverTheCachedTally() {
        let member = houseMember(votes: [vote("5", .yea)])
        let outcome = BillVoteOutcome.recorded([tally(.house, id: "B001278", .nay)])
        let score = AlignmentCalculator.score(for: member, stances: [record("5", .support)]) { _ in outcome }
        #expect(score.agreed == 1)
    }

    @Test func fewDecidedVotesAreFlaggedPreliminary() {
        let member = houseMember(votes: [vote("1", .yea), vote("2", .yea)])
        let score = AlignmentCalculator.score(for: member, stances: [record("1", .support), record("2", .support)], cachedOutcome: noCache)
        #expect(score.percent == 100)
        #expect(score.isPreliminary)
    }

    // MARK: - StancesStore

    private func freshDefaults() -> UserDefaults {
        let name = "StancesStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func bill(_ number: String) -> Bill {
        Bill(title: "Test Act — H.R. \(number)", summary: "", chamber: .house, status: .passedHouse, latestActionDate: Date(), congress: 119, billType: "HR", billNumber: number)
    }

    @Test func storeTogglesReplacesAndClears() {
        let store = StancesStore(defaults: freshDefaults())
        let target = bill("10")

        store.toggle(.support, for: target)
        #expect(store.stance(for: target) == .support)
        #expect(store.records["119-HR-10"]?.billTitle == "Test Act")

        store.toggle(.oppose, for: target)
        #expect(store.stance(for: target) == .oppose)
        #expect(store.records.count == 1)

        store.toggle(.oppose, for: target)
        #expect(store.stance(for: target) == nil)
        #expect(store.records.isEmpty)
    }

    @Test func storeIgnoresBillsWithoutIdentifiers() {
        let store = StancesStore(defaults: freshDefaults())
        let sample = Bill(title: "Sample", summary: "", chamber: .house, status: .introduced, latestActionDate: Date())
        store.toggle(.support, for: sample)
        #expect(store.records.isEmpty)
    }

    @Test func storePersistsAcrossInstances() {
        let defaults = freshDefaults()
        let first = StancesStore(defaults: defaults)
        first.toggle(.support, for: bill("1"))
        first.toggle(.oppose, for: bill("2"))

        let reloaded = StancesStore(defaults: defaults)
        #expect(reloaded.records.count == 2)
        #expect(reloaded.stance(forKey: "119-HR-2") == .oppose)

        reloaded.removeAll()
        #expect(StancesStore(defaults: defaults).records.isEmpty)
    }
}
