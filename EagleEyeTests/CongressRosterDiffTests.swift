//
//  CongressRosterDiffTests.swift
//  EagleEyeTests
//
//  The second slice of the "audit every sitting member of Congress" task: run a
//  Congress.gov `/member` nationwide roster page through `CongressService`'s
//  decode + `MemberDTO -> Representative` mapping and diff the result, member by
//  member, against the authoritative second source pinned in
//  `CongressRosterAuditTests` (the `unitedstates/congress-legislators` snapshot).
//
//  The roster page here is `Fixtures/congress-gov-members-roster.json` — the
//  Congress.gov `/member` payload *shape*, derived from that same snapshot
//  because no Congress.gov / LegiScan key is configured in this tree (see the
//  blocked todo). So this pass pins the field-by-field mapping contract at
//  full-roster scale — name inversion, party, state-name expansion, chamber,
//  district, term-start year, portrait URL presence — and fails loudly on any
//  member present in one source and not the other. The genuine live
//  cross-source reconciliation and portrait-URL resolution is the third subtask.
//

import Testing
import Foundation
@testable import Politica

struct CongressRosterDiffTests {

    let expected = CongressLegislatorsFixture.load()
    let mapped: [Representative] = CongressService.decodeMembers(
        FixtureLoader.data(named: "congress-gov-members-roster")
    )

    var mappedByBioguide: [String: Representative] {
        Dictionary(
            mapped.compactMap { rep in rep.bioguideID.map { ($0, rep) } },
            uniquingKeysWith: { first, _ in first }
        )
    }

    var expectedByBioguide: [String: CongressLegislatorsFixture.Legislator] {
        Dictionary(expected.legislators.map { ($0.bioguide, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The party string the snapshot uses, mapped to the app's `Party`.
    private func party(forSnapshotValue value: String) -> Party {
        switch value {
        case "Democrat": return .democrat
        case "Republican": return .republican
        default: return .independent
        }
    }

    /// Collapses the cosmetic "Last, First, Jr." vs "First Last Jr." comma
    /// variance between the two sources so a name comparison catches a real
    /// inversion bug, not punctuation around a generational suffix.
    private func normalizedName(_ name: String) -> String {
        var out = name
        for suffix in ["Jr.", "Sr.", "III", "IV", "II", "V"] {
            out = out.replacingOccurrences(of: ", \(suffix)", with: " \(suffix)")
        }
        return out.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }

    // MARK: - Provenance

    @Test func rosterFixtureDeclaresItselfDerivedNotLive() throws {
        struct Envelope: Decodable {
            struct Meta: Decodable { let derivedFrom: String }
            let meta: Meta
            enum CodingKeys: String, CodingKey { case meta = "_meta" }
        }
        let env = try JSONDecoder().decode(
            Envelope.self, from: FixtureLoader.data(named: "congress-gov-members-roster")
        )
        #expect(env.meta.derivedFrom.contains("congress-legislators"))
    }

    // MARK: - Shape

    @Test func everyRosterRowDecodesWithABioguideID() {
        #expect(mapped.count == expected.legislators.count,
                "decoded \(mapped.count) members, snapshot has \(expected.legislators.count)")
        for rep in mapped {
            #expect(rep.bioguideID?.isEmpty == false, "\(rep.name) decoded without a Bioguide ID")
        }
        #expect(mappedByBioguide.count == mapped.count, "duplicate Bioguide ID in the decoded roster")
    }

    // MARK: - Membership parity

    @Test func rosterMembershipMatchesTheAuthoritativeSource() {
        let appIDs = Set(mappedByBioguide.keys)
        let snapshotIDs = Set(expectedByBioguide.keys)

        let missingFromApp = snapshotIDs.subtracting(appIDs).sorted()
        let extraInApp = appIDs.subtracting(snapshotIDs).sorted()

        #expect(missingFromApp.isEmpty,
                "in the snapshot but not produced by CongressService: \(missingFromApp)")
        #expect(extraInApp.isEmpty,
                "produced by CongressService but not in the snapshot: \(extraInApp)")
    }

    // MARK: - Per-member fields

    @Test func partyStateChamberAndDistrictMatchPerMember() {
        for (bioguide, leg) in expectedByBioguide {
            guard let rep = mappedByBioguide[bioguide] else { continue }
            let who = "\(leg.officialFull) (\(bioguide))"

            #expect(rep.party == party(forSnapshotValue: leg.party),
                    "party mismatch for \(who): app \(rep.party), snapshot \(leg.party)")

            #expect(rep.state == MapBoundary.stateName(for: leg.state),
                    "state mismatch for \(who): app \(rep.state), snapshot \(leg.state)")

            let expectedOffice: Office = leg.isSenator ? .senator : .representative
            #expect(rep.office == expectedOffice,
                    "chamber mismatch for \(who): app \(rep.office), snapshot \(leg.type)")

            if leg.isSenator {
                #expect(rep.district == nil, "senator \(who) mapped with district \(String(describing: rep.district))")
            } else {
                #expect(rep.district == leg.district,
                        "district mismatch for \(who): app \(String(describing: rep.district)), snapshot \(String(describing: leg.district))")
            }
        }
    }

    @Test func namesRoundTripThroughTheInvertedOrderMapping() {
        for (bioguide, leg) in expectedByBioguide {
            guard let rep = mappedByBioguide[bioguide] else { continue }
            #expect(normalizedName(rep.name) == normalizedName(leg.officialFull),
                    "name mismatch for \(bioguide): app \"\(rep.name)\", snapshot \"\(leg.officialFull)\"")
            // A comma that survives suffix-normalization means the "Last, First"
            // order was never unwound (e.g. "Pelosi, Nancy").
            #expect(!normalizedName(rep.name).contains(","),
                    "\(rep.name) still carries an inverted-order comma")
        }
    }

    @Test func termStartYearMatchesTheCurrentTerm() {
        for (bioguide, leg) in expectedByBioguide {
            guard let rep = mappedByBioguide[bioguide] else { continue }
            let appYear = Calendar.current.component(.year, from: rep.tenureStart)
            let snapshotYear = Int(leg.termStart.prefix(4))
            #expect(appYear == snapshotYear,
                    "term-start year mismatch for \(leg.officialFull) (\(bioguide)): app \(appYear), snapshot \(String(describing: snapshotYear))")
        }
    }

    @Test func everyMappedMemberCarriesAPortraitURL() {
        // The roster page gives every member a `depiction.imageUrl`, so the
        // mapping must surface one for each. Whether it *resolves* (HTTP 200) is
        // the live subtask's job, not this offline pass's.
        for rep in mapped {
            #expect(rep.portraitURL != nil, "\(rep.name) mapped without a portrait URL")
        }
    }
}
