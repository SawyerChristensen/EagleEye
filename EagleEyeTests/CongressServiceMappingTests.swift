//
//  CongressServiceMappingTests.swift
//  EagleEyeTests
//
//  Pins the `MemberDTO -> Representative` mapping seam field by field, one
//  focused fixture per chamber, the way the foreign service tests
//  (`RiksdagServiceTests`, `OireachtasServiceTests`, …) assert their own
//  member mappings. `CongressServiceWireFormatTests` covers the decode plumbing
//  and the name-inversion edge cases; `CongressRosterDiffTests` diffs the whole
//  roster against the authoritative second source. This file is the small,
//  readable "every mapped field lands where it should, with the exact value"
//  check: party, state, district, term dates, and the portrait URL.
//

import Testing
import Foundation
@testable import Politica

struct CongressServiceMappingTests {

    /// Decodes a one-member `/member` roster page and returns the single mapped
    /// `Representative`, failing the test if the fixture didn't map to exactly one.
    private func mapOne(_ json: String) -> Representative {
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 1)
        return members[0]
    }

    private func ymd(_ date: Date) -> DateComponents {
        Calendar.current.dateComponents([.year, .month, .day], from: date)
    }

    // MARK: - House

    @Test func mapsAHouseMemberOntoEveryRepresentativeField() {
        let rep = mapOne("""
        {"members":[
          {"bioguideId":"O000172","name":"Ocasio-Cortez, Alexandria","partyName":"Democratic",
           "state":"New York","district":14,
           "depiction":{"imageUrl":"https://www.congress.gov/img/member/o000172_200.jpg","attribution":"Image courtesy of the Member"},
           "terms":{"item":[{"chamber":"House of Representatives","startYear":2019,"endYear":2025}]}}
        ]}
        """)

        #expect(rep.name == "Alexandria Ocasio-Cortez")
        #expect(rep.party == .democrat)
        #expect(rep.office == .representative)
        #expect(rep.state == "New York")
        #expect(rep.district == 14)
        #expect(rep.bioguideID == "O000172")
        // The portrait URL is carried through verbatim from `depiction.imageUrl`.
        #expect(rep.portraitURL?.absoluteString == "https://www.congress.gov/img/member/o000172_200.jpg")
        // `tenureStart` is Jan 1 of the term's start year.
        #expect(ymd(rep.tenureStart).year == 2019)
        #expect(ymd(rep.tenureStart).month == 1)
        #expect(ymd(rep.tenureStart).day == 1)
        // The roster endpoint carries no office coordinate — it stays at the
        // (0, 0) default until geocoded.
        #expect(rep.hasResolvedCoordinate == false)
        #expect(rep.isNonVotingDelegate == false)
    }

    @Test func mapsAnAtLargeHouseMemberWithNoDistrictNumber() {
        // Wyoming's lone House member: chamber "House of Representatives", but
        // Congress.gov omits the district field rather than sending 0.
        let rep = mapOne("""
        {"members":[
          {"bioguideId":"H001096","name":"Hageman, Harriet M.","partyName":"Republican",
           "state":"Wyoming","district":null,"depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":2023,"endYear":2025}]}}
        ]}
        """)

        #expect(rep.office == .representative)
        #expect(rep.district == nil)
        #expect(rep.party == .republican)
        #expect(rep.state == "Wyoming")
        #expect(rep.isNonVotingDelegate == false)
    }

    // MARK: - Senate

    @Test func mapsASenateMemberOntoEveryRepresentativeField() {
        let rep = mapOne("""
        {"members":[
          {"bioguideId":"C000127","name":"Cantwell, Maria","partyName":"Democratic",
           "state":"Washington","district":null,
           "depiction":{"imageUrl":"https://www.congress.gov/img/member/c000127_200.jpg","attribution":"Image courtesy of the Member"},
           "terms":{"item":[{"chamber":"Senate","startYear":2025,"endYear":2031}]}}
        ]}
        """)

        #expect(rep.name == "Maria Cantwell")
        #expect(rep.party == .democrat)
        #expect(rep.office == .senator)
        #expect(rep.state == "Washington")
        // A senator has no numbered seat.
        #expect(rep.district == nil)
        #expect(rep.bioguideID == "C000127")
        #expect(rep.portraitURL?.absoluteString == "https://www.congress.gov/img/member/c000127_200.jpg")
        #expect(ymd(rep.tenureStart).year == 2025)
        #expect(ymd(rep.tenureStart).month == 1)
        #expect(ymd(rep.tenureStart).day == 1)
        #expect(rep.hasResolvedCoordinate == false)
    }

    @Test func mapsAnIndependentSenatorWhoCaucusesButRegistersAsIndependent() {
        let rep = mapOne("""
        {"members":[
          {"bioguideId":"S000033","name":"Sanders, Bernard","partyName":"Independent",
           "state":"Vermont","district":null,"depiction":null,
           "terms":{"item":[{"chamber":"Senate","startYear":2025,"endYear":2031}]}}
        ]}
        """)

        #expect(rep.party == .independent)
        #expect(rep.office == .senator)
        #expect(rep.district == nil)
    }

    // MARK: - Term dates

    @Test func tenureStartIsTheEarliestTermNotTheMostRecentOne() {
        // Two non-contiguous House stints: `tenureStart` reflects the first one.
        let rep = mapOne("""
        {"members":[
          {"bioguideId":"B000490","name":"Bishop, Sanford D., Jr.","partyName":"Democratic",
           "state":"Georgia","district":2,"depiction":null,
           "terms":{"item":[
             {"chamber":"House of Representatives","startYear":2023,"endYear":2025},
             {"chamber":"House of Representatives","startYear":1993,"endYear":1995},
             {"chamber":"House of Representatives","startYear":2011,"endYear":2013}]}}
        ]}
        """)

        #expect(rep.office == .representative)
        #expect(rep.district == 2)
        #expect(ymd(rep.tenureStart).year == 1993)
    }

    @Test func chamberFollowsTheLatestTermForACrossChamberCareer() {
        // Served in the House, then moved to the Senate: the office is read off
        // the most recent term, but tenure still counts from the first House year.
        let rep = mapOne("""
        {"members":[
          {"bioguideId":"X000001","name":"Rivera, Dana","partyName":"Republican",
           "state":"Ohio","district":null,"depiction":null,
           "terms":{"item":[
             {"chamber":"House of Representatives","startYear":2013,"endYear":2019},
             {"chamber":"Senate","startYear":2019,"endYear":2025}]}}
        ]}
        """)

        #expect(rep.office == .senator)
        #expect(rep.district == nil)
        #expect(ymd(rep.tenureStart).year == 2013)
    }

    @Test func tenureStartFallsBackToNowWhenNoTermCarriesAStartYear() {
        let rep = mapOne("""
        {"members":[
          {"bioguideId":"X000002","name":"Nguyen, Kim","partyName":"Democratic",
           "state":"Texas","district":7,"depiction":null,"terms":null}
        ]}
        """)

        // No terms at all: chamber is inferred from the district (present -> House)
        // and tenureStart falls back to roughly now.
        #expect(rep.office == .representative)
        #expect(rep.district == 7)
        #expect(abs(rep.tenureStart.timeIntervalSinceNow) < 5)
    }

    // MARK: - Portrait URL

    @Test func portraitURLIsNilWhenTheDepictionIsAbsentOrCarriesNoImage() {
        let noDepiction = mapOne("""
        {"members":[
          {"bioguideId":"X000003","name":"Park, Grace","partyName":"Democratic",
           "state":"California","district":30,"depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":2025,"endYear":2027}]}}
        ]}
        """)
        #expect(noDepiction.portraitURL == nil)

        let emptyImageURL = mapOne("""
        {"members":[
          {"bioguideId":"X000004","name":"Park, Grace","partyName":"Democratic",
           "state":"California","district":30,"depiction":{"imageUrl":null,"attribution":"Congress"},
           "terms":{"item":[{"chamber":"House of Representatives","startYear":2025,"endYear":2027}]}}
        ]}
        """)
        #expect(emptyImageURL.portraitURL == nil)
    }
}
