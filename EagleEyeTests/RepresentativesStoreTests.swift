//
//  RepresentativesStoreTests.swift
//  EagleEyeTests
//
//  Exercises the district → member half of the ZIP → coordinate → district →
//  member chain `RepresentativesStore` runs, plus the store's ZIP input
//  validation and its location-state transitions.
//
//  `delegation(from:district:)` is the seam where a resolved district — or a
//  geocoder miss that leaves the district unknown — is narrowed to the three
//  members the app shows. These tests pin the exact match, that an unknown or
//  unseated district never borrows another's member, the six at-large states (AK/DE/ND/SD/VT/WY), and the senators-first
//  ordering. The coordinate → district and coordinate → state hops need
//  injectable seams before they can be driven here; see "TO DO.md".
//

import Testing
import Foundation
@testable import Politica

struct RepresentativesStoreTests {

    // MARK: - Builders

    private func senator(
        _ name: String, party: Party = .democrat, state: String = "California"
    ) -> Representative {
        Representative(name: name, party: party, office: .senator, state: state,
                       officeLatitude: 0, officeLongitude: 0)
    }

    private func houseMember(
        _ name: String, district: Int?, party: Party = .democrat, state: String = "California"
    ) -> Representative {
        Representative(name: name, party: party, office: .representative, state: state,
                       district: district, bioguideID: name, officeLatitude: 0, officeLongitude: 0)
    }

    // MARK: - delegation(from:district:) — district → member

    @Test func exactDistrictMatchSeatsThatHouseMember() {
        let members = [
            senator("Sen A"), senator("Sen B", party: .republican),
            houseMember("Rep 3", district: 3),
            houseMember("Rep 7", district: 7),
            houseMember("Rep 11", district: 11),
        ]
        let result = RepresentativesStore.delegation(from: members, district: 7)
        #expect(result.count == 3)
        #expect(result.filter { $0.office == .senator }.count == 2)
        #expect(result.first { $0.office == .representative }?.district == 7)
    }

    @Test func anUnknownOrUnseatedDistrictNamesNobody() {
        // A geocoder miss (district nil), or a resolved district with no seated
        // member: showing any of these members would be a wrong answer.
        let members = [
            senator("Sen A"), senator("Sen B", party: .republican),
            houseMember("Rep 3", district: 3),
            houseMember("Rep 7", district: 7),
            houseMember("Rep 11", district: 11),
        ]
        for lookup in [nil, 5, 99] as [Int?] {
            let result = RepresentativesStore.delegation(from: members, district: lookup)
            #expect(result.allSatisfy { $0.office == .senator },
                    "district lookup \(String(describing: lookup)) borrowed another district's member")
            #expect(result.count == 2)
        }
    }

    @Test func theOtherMemberOfATwoSeatStateIsNotBorrowedForAVacancy() {
        let members = [senator("Sen A"), senator("Sen B"), houseMember("Rep 2", district: 2)]
        #expect(RepresentativesStore.delegation(from: members, district: 1).count == 2)
        #expect(RepresentativesStore.delegation(from: members, district: 2).count == 3)
    }

    @Test func atLargeStatesSeatTheirLoneHouseMemberForAnyDistrictLookup() {
        // AK, DE, ND, SD, VT and WY each elect a single at-large House member,
        // which Congress.gov returns with no district number. Whatever the Census
        // geocoder reports — nil, 0 for an at-large district, or a stray number —
        // that lone member is the one seated.
        for state in ["AK", "DE", "ND", "SD", "VT", "WY"] {
            let members = [
                senator("\(state) Sen 1", state: state),
                senator("\(state) Sen 2", party: .republican, state: state),
                houseMember("\(state) At-Large", district: nil, state: state),
            ]
            for lookup in [nil, 0, 4] as [Int?] {
                let result = RepresentativesStore.delegation(from: members, district: lookup)
                #expect(result.count == 3, "\(state): expected 2 senators + 1 at-large member")
                let rep = result.first { $0.office == .representative }
                #expect(rep?.name == "\(state) At-Large",
                        "\(state): at-large member not seated for district lookup \(String(describing: lookup))")
                #expect(rep?.district == nil)
            }
        }
    }

    @Test func senatorsAreAlwaysIncludedAndComeFirst() {
        let members = [
            houseMember("Rep 11", district: 11),
            senator("Sen A"),
            houseMember("Rep 3", district: 3),
            senator("Sen B", party: .republican),
        ]
        let result = RepresentativesStore.delegation(from: members, district: 3)
        #expect(result.map(\.office) == [.senator, .senator, .representative])
        #expect(result.last?.district == 3)
    }

    @Test func aDelegationWithNoHouseMembersIsJustTheSenators() {
        let members = [senator("Sen A"), senator("Sen B", party: .republican)]
        let result = RepresentativesStore.delegation(from: members, district: 5)
        #expect(result.count == 2)
        #expect(result.allSatisfy { $0.office == .senator })
        #expect(Set(result) == Set(members))
    }

    @Test func anEmptyRosterYieldsAnEmptyDelegation() {
        #expect(RepresentativesStore.delegation(from: [], district: 5).isEmpty)
        #expect(RepresentativesStore.delegation(from: [], district: nil).isEmpty)
    }

    // MARK: - loadDelegation(forZIP:) — input validation

    @MainActor
    @Test(arguments: ["", "1234", "123456", "abcde", "9021a", "   ", "90210-1234"])
    func rejectsMalformedZIPWithoutStartingALoad(zip: String) async {
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
        let store = RepresentativesStore()
        await store.loadDelegation(forZIP: zip)
        #expect(store.statusMessage == "Enter a valid 5-digit ZIP code.")
        #expect(store.loadState == .locating)
    }

    // MARK: - Location-state transitions

    @MainActor
    @Test func beginLocatingMovesToLoadingAndClearsAnyMessage() {
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
        let store = RepresentativesStore()
        store.locationAccessDenied()
        store.beginLocating()
        #expect(store.loadState == .loading)
        #expect(store.statusMessage == nil)
    }

    @MainActor
    @Test func locationAccessDeniedMovesToDeniedWithAPrompt() {
        UserDefaults.standard.removeObject(forKey: "cachedDelegation")
        let store = RepresentativesStore()
        store.locationAccessDenied()
        #expect(store.loadState == .denied)
        #expect(store.statusMessage?.isEmpty == false)
    }
}
