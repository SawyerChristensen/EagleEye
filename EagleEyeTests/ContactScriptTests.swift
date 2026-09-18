//
//  ContactScriptTests.swift
//  EagleEyeTests
//
//  Pins the wording rules behind the "Contact Your Reps" call script
//  (`ContactScript`): who still has a vote ahead of them at each bill stage,
//  who is flagged "Votes next", how the ask changes with the user's stance,
//  the fill-in blanks, and `tel:` URL construction.
//

import Testing
import Foundation
@testable import Politica

struct ContactScriptTests {

    private func bill(_ status: BillStatus, chamber: Chamber = .house, failed: Chamber? = nil) -> Bill {
        Bill(title: "PROOF Act — H.R. 10326", summary: "", chamber: chamber, status: status, latestActionDate: Date(), failedChamber: failed, congress: 119, billType: "HR", billNumber: "10326")
    }

    private let senator = Representative(name: "Ron Wyden", party: .democrat, office: .senator, state: "Oregon", officeLatitude: 0, officeLongitude: 0)
    private let houseMember = Representative(name: "Suzanne Bonamici", party: .democrat, office: .representative, state: "Oregon", district: 1, officeLatitude: 0, officeLongitude: 0)

    @Test func timingFollowsTheBillThroughBothChambers() {
        #expect(ContactScript.timing(for: houseMember, on: bill(.inCommittee)) == .beforeVote)
        #expect(ContactScript.timing(for: senator, on: bill(.inCommittee)) == .beforeVote)
        #expect(ContactScript.timing(for: houseMember, on: bill(.passedHouse)) == .afterVote)
        #expect(ContactScript.timing(for: senator, on: bill(.passedHouse)) == .beforeVote)
        #expect(ContactScript.timing(for: houseMember, on: bill(.passedSenate, chamber: .senate)) == .beforeVote)
        #expect(ContactScript.timing(for: senator, on: bill(.passedSenate, chamber: .senate)) == .afterVote)
        #expect(ContactScript.timing(for: senator, on: bill(.toPresident)) == .afterVote)
        #expect(ContactScript.timing(for: senator, on: bill(.enacted)) == .afterVote)
        #expect(ContactScript.timing(for: senator, on: bill(.passedHouse, failed: .senate)) == .afterVote)
    }

    @Test func upNextFlagsOnlyTheChamberHoldingTheBill() {
        #expect(ContactScript.isUpNext(houseMember, on: bill(.introduced)))
        #expect(!ContactScript.isUpNext(senator, on: bill(.introduced)))
        #expect(ContactScript.isUpNext(senator, on: bill(.passedHouse)))
        #expect(!ContactScript.isUpNext(houseMember, on: bill(.passedHouse)))
        #expect(!ContactScript.isUpNext(senator, on: bill(.enacted)))
        #expect(!ContactScript.isUpNext(senator, on: bill(.passedHouse, failed: .senate)))
    }

    @Test func scriptNamesTheMemberTheBillAndTheAsk() {
        let text = ContactScript.script(bill: bill(.passedHouse), representative: senator, stance: .oppose, callerName: "Sam", callerPlace: "Portland")
        #expect(text.contains("Sam"))
        #expect(text.contains("Portland"))
        #expect(text.contains("Senator Wyden"))
        #expect(text.contains("PROOF Act (H.R. 10326)"))
        #expect(text.contains("vote NO"))
    }

    @Test func supportBeforeTheVoteAsksForYes() {
        let text = ContactScript.script(bill: bill(.inCommittee), representative: houseMember, stance: .support, callerName: "", callerPlace: "")
        #expect(text.contains("vote YES"))
        #expect(text.contains("Representative Bonamici"))
        // Blank caller details fall back to fill-in placeholders.
        #expect(text.contains("[your name]"))
        #expect(text.contains("[your city or ZIP code]"))
    }

    @Test func afterTheVoteNeverAsksForAVote() {
        for stance in [BillStance.support, .oppose, nil] {
            let text = ContactScript.script(bill: bill(.enacted), representative: senator, stance: stance, callerName: "Sam", callerPlace: "Portland")
            #expect(!text.contains("vote YES"))
            #expect(!text.contains("vote NO"))
        }
    }

    @Test func phoneURLKeepsOnlyDigits() {
        #expect(ContactScript.phoneURL(for: "(202) 224-5244")?.absoluteString == "tel:2022245244")
        #expect(ContactScript.phoneURL(for: "224-5244") == nil)
        #expect(ContactScript.phoneURL(for: nil) == nil)
    }
}
