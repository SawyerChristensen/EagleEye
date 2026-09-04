//
//  CongressRosterAuditTests.swift
//  EagleEyeTests
//
//  The first slice of the "audit every sitting member of Congress" task: a
//  repeatable, offline check of the *authoritative second source* the later
//  app-vs-roster diff is measured against — a trimmed snapshot of the public
//  `unitedstates/congress-legislators` `legislators-current` dataset, bundled
//  under `Fixtures/`.
//
//  This file pins the shape and the totals that snapshot must satisfy — 100
//  senators, two per state; 435 voting House seats (minus any vacancies); the
//  six non-voting delegates — so a stale or corrupt refresh of the fixture
//  fails loudly here before it is ever trusted as a reference. The
//  `CongressService` + `RepresentativesStore` diff against this fixture, and
//  the live Congress.gov cross-check, are the next two subtasks.
//

import Testing
import Foundation
@testable import Politica

// MARK: - Fixture model

/// Decoder for `Fixtures/congress-legislators-current.json` — a field-trimmed
/// snapshot of <https://unitedstates.github.io/congress-legislators/legislators-current.json>,
/// keeping only each legislator's current (last) term and the fields the roster
/// audit compares: name, party, state, district / Senate class, and term dates.
struct CongressLegislatorsFixture: Decodable {

    struct Meta: Decodable {
        let retrieved: String
        let source: String
        let upstreamLastModified: String
    }

    struct Legislator: Decodable {
        let bioguide: String
        let officialFull: String
        let first: String
        let last: String
        /// `"sen"` or `"rep"` — the type of the current term.
        let type: String
        /// Two-letter state / territory code.
        let state: String
        /// House district; `0` for an at-large seat or a territory delegate;
        /// `nil` for a senator.
        let district: Int?
        /// `"Democrat"`, `"Republican"` or `"Independent"`.
        let party: String
        /// Senate class 1–3; `nil` for a representative.
        let senateClass: Int?
        let termStart: String
        let termEnd: String

        var isSenator: Bool { type == "sen" }
        var isRepresentative: Bool { type == "rep" }
    }

    let meta: Meta
    let legislators: [Legislator]

    enum CodingKeys: String, CodingKey {
        case meta = "_meta"
        case legislators
    }

    /// The six jurisdictions that send a non-voting delegate / resident
    /// commissioner rather than a full voting member.
    static let nonVotingDelegateStates: Set<String> = ["DC", "PR", "GU", "VI", "AS", "MP"]

    /// The 50 states, two-letter postal codes.
    static let fiftyStateCodes: Set<String> = [
        "AL", "AK", "AZ", "AR", "CA", "CO", "CT", "DE", "FL", "GA",
        "HI", "ID", "IL", "IN", "IA", "KS", "KY", "LA", "ME", "MD",
        "MA", "MI", "MN", "MS", "MO", "MT", "NE", "NV", "NH", "NJ",
        "NM", "NY", "NC", "ND", "OH", "OK", "OR", "PA", "RI", "SC",
        "SD", "TN", "TX", "UT", "VT", "VA", "WA", "WV", "WI", "WY",
    ]

    static func load(file: StaticString = #filePath) -> CongressLegislatorsFixture {
        let data = FixtureLoader.data(named: "congress-legislators-current", file: file)
        return try! JSONDecoder().decode(CongressLegislatorsFixture.self, from: data)
    }
}

/// Locates a bundled test fixture: the test bundle first, then — for setups
/// where the resource is not copied — the `Fixtures/` folder next to this
/// source file.
enum FixtureLoader {
    private final class BundleToken {}

    static func data(named name: String, file: StaticString = #filePath) -> Data {
        if let url = Bundle(for: BundleToken.self).url(forResource: name, withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            return data
        }
        let dir = URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
        let url = dir.appendingPathComponent("Fixtures/\(name).json")
        return try! Data(contentsOf: url)
    }
}

private let fixtureDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()

// MARK: - Tests

struct CongressRosterAuditTests {

    let roster = CongressLegislatorsFixture.load()

    var senators: [CongressLegislatorsFixture.Legislator] {
        roster.legislators.filter(\.isSenator)
    }

    /// House members from the 50 states — the seats that count toward 435.
    var votingRepresentatives: [CongressLegislatorsFixture.Legislator] {
        roster.legislators.filter { $0.isRepresentative && !CongressLegislatorsFixture.nonVotingDelegateStates.contains($0.state) }
    }

    var delegates: [CongressLegislatorsFixture.Legislator] {
        roster.legislators.filter { $0.isRepresentative && CongressLegislatorsFixture.nonVotingDelegateStates.contains($0.state) }
    }

    // MARK: Shape

    @Test func fixtureDecodesAndCarriesAProvenanceStamp() {
        #expect(!roster.legislators.isEmpty)
        #expect(!roster.meta.retrieved.isEmpty)
        #expect(roster.meta.source.contains("congress-legislators"))
        // A fixture more than a year stale is almost certainly wrong: a whole
        // election has happened. Refresh it (see the file header) when this trips.
        if let retrieved = fixtureDateFormatter.date(from: roster.meta.retrieved) {
            #expect(
                Date().timeIntervalSince(retrieved) < 400 * 24 * 60 * 60,
                "congress-legislators fixture snapshot (\(roster.meta.retrieved)) is over a year old — refresh it"
            )
        } else {
            Issue.record("meta.retrieved is not a yyyy-MM-dd date: \(roster.meta.retrieved)")
        }
    }

    @Test func bioguideIDsAreUnique() {
        let ids = roster.legislators.map(\.bioguide)
        #expect(Set(ids).count == ids.count, "duplicate Bioguide ID in the roster fixture")
    }

    @Test func everyLegislatorHasTheCoreAuditFields() {
        for member in roster.legislators {
            let who = "\(member.officialFull) (\(member.bioguide), \(member.state))"
            #expect(!member.bioguide.trimmingCharacters(in: .whitespaces).isEmpty, "empty Bioguide ID")
            #expect(!member.officialFull.trimmingCharacters(in: .whitespaces).isEmpty, "empty name for \(member.bioguide)")
            #expect(member.state.count == 2 && member.state == member.state.uppercased(), "bad state code for \(who)")
            #expect(["Democrat", "Republican", "Independent"].contains(member.party), "unmapped party '\(member.party)' for \(who)")
            #expect(["sen", "rep"].contains(member.type), "unknown term type '\(member.type)' for \(who)")

            guard
                let start = fixtureDateFormatter.date(from: member.termStart),
                let end = fixtureDateFormatter.date(from: member.termEnd)
            else {
                Issue.record("unparseable term dates for \(who): \(member.termStart)–\(member.termEnd)")
                continue
            }
            #expect(end > start, "term ends on/before it starts for \(who)")
        }
    }

    // MARK: Totals

    @Test func oneHundredSenatorsTwoFromEveryState() {
        #expect(senators.count == 100, "expected 100 senators, found \(senators.count)")

        let byState = Dictionary(grouping: senators, by: \.state)
        #expect(Set(byState.keys) == CongressLegislatorsFixture.fiftyStateCodes, "senator states are not exactly the 50")
        for (state, group) in byState {
            #expect(group.count == 2, "\(state) has \(group.count) senators, expected 2")
        }
    }

    @Test func everySenatorHasAClassAndNoDistrict() {
        for senator in senators {
            #expect(senator.district == nil, "\(senator.officialFull) is a senator with a district")
            #expect((1...3).contains(senator.senateClass ?? -1), "\(senator.officialFull) has Senate class \(String(describing: senator.senateClass))")
        }
    }

    @Test func votingHouseSeatsMatch435LessVacancies() {
        let count = votingRepresentatives.count
        // The dataset lists seated members only; the House has 435 voting seats,
        // so a handful may be vacant between a resignation and the special
        // election. A count outside this band means the fixture is wrong, not
        // that ten seats are empty.
        #expect((430...435).contains(count), "expected 430–435 seated voting representatives, found \(count)")

        // No state may exceed its apportioned delegation's ceiling — California,
        // the largest, has 52.
        let byState = Dictionary(grouping: votingRepresentatives, by: \.state)
        for (state, group) in byState {
            #expect(group.count <= 52, "\(state) has \(group.count) House members — more than any state is apportioned")
        }
        #expect(Set(byState.keys).isSubset(of: CongressLegislatorsFixture.fiftyStateCodes), "a voting representative sits for a non-state")
    }

    @Test func everyRepresentativeHasADistrictAndNoSenateClass() {
        for rep in roster.legislators.filter(\.isRepresentative) {
            #expect(rep.senateClass == nil, "\(rep.officialFull) is a representative with a Senate class")
            #expect((rep.district ?? -1) >= 0, "\(rep.officialFull) has district \(String(describing: rep.district)) — at-large should be 0")
        }
    }

    @Test func sixNonVotingDelegatesOnePerTerritory() {
        #expect(delegates.count == 6, "expected 6 non-voting delegates, found \(delegates.count)")
        #expect(Set(delegates.map(\.state)) == CongressLegislatorsFixture.nonVotingDelegateStates, "delegate territories are not exactly the six")
    }

    @Test func totalRosterIsSenatorsPlusHousePlusDelegates() {
        #expect(roster.legislators.count == senators.count + votingRepresentatives.count + delegates.count)
    }
}
