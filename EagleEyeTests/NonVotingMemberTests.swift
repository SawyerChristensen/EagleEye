//
//  NonVotingMemberTests.swift
//  EagleEyeTests
//
//  Pins what the app does with the six non-voting House members — the Delegates
//  for D.C., Guam, the U.S. Virgin Islands, American Samoa and the Northern
//  Mariana Islands, plus Puerto Rico's Resident Commissioner. The decision
//  (see `docs/NonVotingMembers.md`) is that the app *seats* them: they map
//  through `CongressService` like an at-large House member and
//  `RepresentativesStore.delegation(from:district:)` shows them as the user's
//  sole House member. These tests assert that, and that the model can tell them
//  apart from a voting member via `isNonVotingDelegate`.
//

import Testing
import Foundation
@testable import Politica

struct NonVotingMemberTests {

    // A `/member` roster page of all six delegates in the *live* Congress.gov
    // shape: chamber "House of Representatives", no `district` key at all.
    private static let liveShapeRoster = """
    {"members":[
      {"bioguideId":"N000147","name":"Norton, Eleanor Holmes","partyName":"Democratic",
       "state":"District of Columbia","depiction":{"imageUrl":"https://www.congress.gov/img/member/n000147_200.jpg"},
       "terms":{"item":[{"chamber":"House of Representatives","startYear":1991,"endYear":2025}]}},
      {"bioguideId":"H001101","name":"Hernández, Pablo José","partyName":"Democratic",
       "state":"Puerto Rico","depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2025,"endYear":2029}]}},
      {"bioguideId":"M001218","name":"Moylan, James C.","partyName":"Republican",
       "state":"Guam","depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2023,"endYear":2025}]}},
      {"bioguideId":"P000610","name":"Plaskett, Stacey E.","partyName":"Democratic",
       "state":"U.S. Virgin Islands","depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2015,"endYear":2025}]}},
      {"bioguideId":"R000600","name":"Radewagen, Aumua Amata Coleman","partyName":"Republican",
       "state":"American Samoa","depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2015,"endYear":2025}]}},
      {"bioguideId":"K000401","name":"King-Hinds, Kimberlyn","partyName":"Republican",
       "state":"Northern Mariana Islands","depiction":null,
       "terms":{"item":[{"chamber":"House of Representatives","startYear":2025,"endYear":2027}]}}
    ]}
    """

    // MARK: - Mapping

    @Test func delegatesDecodeAsSeatedNonVotingRepresentatives() {
        let members = CongressService.decodeMembers(Data(Self.liveShapeRoster.utf8))
        #expect(members.count == 6)
        for member in members {
            #expect(member.office == .representative, "\(member.name) did not map to the House")
            #expect(member.district == nil, "\(member.name) mapped with a district number")
            #expect(member.bioguideID?.isEmpty == false)
            #expect(member.isNonVotingDelegate, "\(member.name) not flagged as a non-voting delegate")
        }
        #expect(Set(members.map(\.state)) ==
                Set(Representative.nonVotingDelegateJurisdictionCodes.map { MapBoundary.stateName(for: $0) }))
    }

    @Test func delegateWithExplicitZeroDistrictIsStillADelegate() {
        // The bundled roster fixture encodes the seat as `district: 0` rather
        // than omitting it; the flag must catch that shape too.
        let json = """
        {"members":[
          {"bioguideId":"N000147","name":"Norton, Eleanor Holmes","partyName":"Democratic",
           "state":"District of Columbia","district":0,"depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":1991,"endYear":2025}]}}
        ]}
        """
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 1)
        #expect(members[0].district == 0)
        #expect(members[0].isNonVotingDelegate)
    }

    @Test func atLargeVotingStateRepresentativesAreNotDelegates() {
        let json = """
        {"members":[
          {"bioguideId":"H001096","name":"Hageman, Harriet M.","partyName":"Republican",
           "state":"Wyoming","depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":2023,"endYear":2025}]}},
          {"bioguideId":"B001309","name":"Begich, Nicholas J., III","partyName":"Republican",
           "state":"Alaska","depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":2025,"endYear":2027}]}}
        ]}
        """
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 2)
        for member in members {
            #expect(member.office == .representative)
            #expect(member.district == nil)
            #expect(!member.isNonVotingDelegate, "\(member.name) (at-large state seat) wrongly flagged")
        }
    }

    @Test func ordinaryMembersAreNotDelegates() {
        let json = """
        {"members":[
          {"bioguideId":"P000197","name":"Pelosi, Nancy","partyName":"Democratic",
           "state":"California","district":11,"depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":1987,"endYear":2025}]}},
          {"bioguideId":"P000145","name":"Padilla, Alex","partyName":"Democratic",
           "state":"California","district":null,"depiction":null,
           "terms":{"item":[{"chamber":"Senate","startYear":2021,"endYear":2029}]}}
        ]}
        """
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 2)
        #expect(!members[0].isNonVotingDelegate)
        #expect(!members[1].isNonVotingDelegate)
        #expect(members[1].office == .senator)
    }

    // MARK: - Display

    @Test func delegateSubtitleAndRoleNameTheSeat() {
        let members = CongressService.decodeMembers(Data(Self.liveShapeRoster.utf8))
        let byState = Dictionary(uniqueKeysWithValues: members.map { ($0.state, $0) })

        let dc = try! #require(byState[MapBoundary.stateName(for: "DC")])
        #expect(dc.officeTitle == "Delegate")
        #expect(dc.roleDescription.hasPrefix("Delegate,"))
        #expect(dc.subtitle.hasPrefix("Delegate · "))
        #expect(!dc.subtitle.contains("Rep."))

        let pr = try! #require(byState[MapBoundary.stateName(for: "PR")])
        #expect(pr.officeTitle == "Resident Commissioner")
        #expect(pr.roleDescription.hasPrefix("Resident Commissioner,"))
        #expect(pr.subtitle.hasPrefix("Resident Commissioner · "))
    }

    // MARK: - Whole-roster fixture

    @Test func bundledRosterFixtureSeatsExactlySixNonVotingDelegates() {
        let roster = CongressService.decodeMembers(FixtureLoader.data(named: "congress-gov-members-roster"))
        let delegates = roster.filter(\.isNonVotingDelegate)

        #expect(delegates.count == 6, "expected 6 non-voting delegates in the roster fixture, found \(delegates.count)")
        #expect(Set(delegates.map(\.state)) ==
                Set(CongressLegislatorsFixture.nonVotingDelegateStates.map { MapBoundary.stateName(for: $0) }),
                "delegate jurisdictions are not exactly the six")
        for delegate in delegates {
            #expect(delegate.office == .representative)
            #expect((delegate.district ?? 0) == 0, "\(delegate.name) carries a numbered district")
        }
    }

    @Test func theSixJurisdictionsMatchTheRosterAudit() {
        #expect(Representative.nonVotingDelegateJurisdictionCodes == CongressLegislatorsFixture.nonVotingDelegateStates)
    }

    @Test func jurisdictionNamesStayInStepWithMapBoundary() {
        // `Representative` carries the six full names as literals (it is compiled
        // into the widget extension, which has no map-boundary code); this pins
        // them to the canonical `MapBoundary` spellings.
        for code in Representative.nonVotingDelegateJurisdictionCodes {
            #expect(Representative.nonVotingDelegateJurisdictionNamesByCode[code] == MapBoundary.stateName(for: code),
                    "full name for \(code) has drifted from MapBoundary")
        }
    }

    // MARK: - Delegation seam

    @Test func delegationSeatsALoneDelegateWhateverTheDistrictLookupReturns() {
        let norton = Representative(
            name: "Eleanor Holmes Norton", party: .democrat, office: .representative,
            state: "District of Columbia", district: nil, bioguideID: "N000147",
            officeLatitude: 0, officeLongitude: 0
        )
        // District unknown (no fix / geocoder miss): the lone delegate is still seated.
        #expect(RepresentativesStore.delegation(from: [norton], district: nil) == [norton])
        // The Census geocoder returns D.C.'s unnumbered delegate district (98),
        // which matches no `district` on the delegate — the fallback still seats them.
        #expect(RepresentativesStore.delegation(from: [norton], district: 98) == [norton])
    }

    @Test func delegationLeavesAnOrdinaryStateDelegationUnchanged() {
        let senA = Representative(name: "Sen A", party: .democrat, office: .senator,
                                 state: "California", officeLatitude: 0, officeLongitude: 0)
        let senB = Representative(name: "Sen B", party: .republican, office: .senator,
                                 state: "California", officeLatitude: 0, officeLongitude: 0)
        let rep5 = Representative(name: "Rep 5", party: .democrat, office: .representative,
                                 state: "California", district: 5, bioguideID: "X", officeLatitude: 0, officeLongitude: 0)
        let rep12 = Representative(name: "Rep 12", party: .democrat, office: .representative,
                                  state: "California", district: 12, bioguideID: "Y", officeLatitude: 0, officeLongitude: 0)

        let result = RepresentativesStore.delegation(from: [senA, senB, rep5, rep12], district: 12)
        #expect(result.count == 3)
        #expect(result.filter { $0.office == .senator }.count == 2)
        #expect(result.first(where: { $0.office == .representative })?.district == 12)
    }
}
