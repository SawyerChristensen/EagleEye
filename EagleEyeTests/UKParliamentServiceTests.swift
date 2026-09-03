//
//  UKParliamentServiceTests.swift
//  EagleEyeTests
//
//  Covers the wire-format decode + mapping path for each UK Parliament API
//  endpoint (`members-api` / `bills-api` / `commonsvotes-api`) plus the lenient
//  `UKParliamentDate` parser, using inline fixtures shaped like what the real
//  endpoints return. Mirrors `HistoricalStockPriceServiceTests`' fixture style.
//

import Testing
import Foundation
@testable import Politica

struct UKParliamentServiceTests {

    // MARK: - Members (members-api `Members/Search`)

    @Test func decodesMemberSearchPage() {
        let json = """
        {"items":[
          {"value":{"id":4514,"nameDisplayAs":"Sir Keir Starmer",
            "latestParty":{"name":"Labour","abbreviation":"Lab"},
            "latestHouseMembership":{"membershipFrom":"Holborn and St Pancras","house":1,
              "membershipStartDate":"2015-05-07T00:00:00"},
            "thumbnailUrl":"https://members-api.parliament.uk/api/Members/4514/Thumbnail"}},
          {"value":{"id":3474,"nameDisplayAs":"Lord Foobar",
            "latestParty":{"name":"Crossbench","abbreviation":null},
            "latestHouseMembership":{"membershipFrom":null,"house":2,
              "membershipStartDate":"2011-01-19T00:00:00"},
            "thumbnailUrl":null}}
        ]}
        """
        let members = UKParliamentService.decodeMembers(Data(json.utf8))
        #expect(members.count == 2)

        let commons = members[0]
        #expect(commons.name == "Sir Keir Starmer")
        #expect(commons.party == "Labour")
        #expect(commons.partyAbbreviation == "Lab")
        #expect(commons.house == .commons)
        #expect(commons.constituency == "Holborn and St Pancras")
        #expect(commons.parliamentID == 4514)
        #expect(commons.membershipStart != nil)
        #expect(commons.thumbnailURL != nil)

        let lords = members[1]
        #expect(lords.house == .lords)
        // Lords members sit for no geographic seat.
        #expect(lords.constituency == nil)
        #expect(lords.partyAbbreviation == nil)
        #expect(lords.thumbnailURL == nil)
    }

    @Test func decodeMembersDropsRowsWithNoName() {
        let json = """
        {"items":[
          {"value":{"id":1,"nameDisplayAs":"","latestParty":null,"latestHouseMembership":null,"thumbnailUrl":null}},
          {"value":{"id":2,"nameDisplayAs":"Real MP","latestParty":null,
            "latestHouseMembership":{"membershipFrom":"Somewhere","house":1,"membershipStartDate":null},"thumbnailUrl":null}}
        ]}
        """
        let members = UKParliamentService.decodeMembers(Data(json.utf8))
        #expect(members.count == 1)
        #expect(members[0].name == "Real MP")
        // Missing party falls back rather than dropping the row.
        #expect(members[0].party == "Unknown")
    }

    @Test func decodeMembersReturnsEmptyOnGarbage() {
        #expect(UKParliamentService.decodeMembers(Data("not json".utf8)).isEmpty)
    }

    // MARK: - Bills (bills-api)

    @Test func decodesBillListPage() {
        let json = """
        {"items":[
          {"billId":3760,"shortTitle":"Renters' Rights Bill",
            "currentStage":{"description":"Committee stage"},
            "originatingHouse":"Commons","isAct":false,"lastUpdate":"2024-11-12T14:03:22.123"},
          {"billId":3521,"shortTitle":"Safety of Rwanda (Asylum and Immigration) Act 2024",
            "currentStage":{"description":"Royal Assent"},
            "originatingHouse":"Lords","isAct":true,"lastUpdate":"2024-04-25T00:00:00"}
        ]}
        """
        let bills = UKParliamentService.decodeBills(Data(json.utf8))
        #expect(bills.count == 2)

        let renters = bills[0]
        #expect(renters.title == "Renters' Rights Bill")
        #expect(renters.summary == nil)
        #expect(renters.currentStage == "Committee stage")
        #expect(renters.originatingHouse == .commons)
        #expect(renters.isAct == false)
        #expect(renters.lastUpdated != nil)
        #expect(renters.parliamentID == 3760)

        #expect(bills[1].originatingHouse == .lords)
        #expect(bills[1].isAct == true)
    }

    @Test func decodesBillDetailWithLongTitleSummary() {
        let json = """
        {"billId":3760,"shortTitle":"Renters' Rights Bill",
          "longTitle":"A Bill to make provision changing the law about rented homes.",
          "currentStage":{"description":"Committee stage"},
          "originatingHouse":"Commons","isAct":false,"lastUpdate":"2024-11-12T14:03:22"}
        """
        let bill = UKParliamentService.decodeBillDetail(Data(json.utf8))
        #expect(bill?.title == "Renters' Rights Bill")
        #expect(bill?.summary == "A Bill to make provision changing the law about rented homes.")
        #expect(bill?.parliamentID == 3760)
    }

    @Test func decodeBillDetailReturnsNilOnGarbage() {
        #expect(UKParliamentService.decodeBillDetail(Data("{}".utf8)) == nil)
        #expect(UKParliamentService.decodeBillDetail(Data("not json".utf8)) == nil)
    }

    // MARK: - Divisions (commonsvotes-api)

    @Test func decodesDivisionSearchPage() {
        let json = """
        [
          {"DivisionId":1745,"Date":"2024-10-09T00:00:00","Title":"Renters' Rights Bill: Second Reading",
            "AyeCount":313,"NoCount":3},
          {"DivisionId":1740,"Date":"2024-10-08T00:00:00","Title":"Budget Resolution No. 1",
            "AyeCount":330,"NoCount":190}
        ]
        """
        let divisions = UKParliamentService.decodeDivisions(Data(json.utf8))
        #expect(divisions.count == 2)

        let second = divisions[0]
        #expect(second.title == "Renters' Rights Bill: Second Reading")
        #expect(second.ayeCount == 313)
        #expect(second.noCount == 3)
        #expect(second.passed == true)
        #expect(second.parliamentID == 1745)
        #expect(second.memberVotes.isEmpty)
        #expect(second.date != nil)
    }

    @Test func decodesDivisionDetailWithMemberLobbies() {
        let json = """
        {"DivisionId":1745,"Date":"2024-10-09T00:00:00","Title":"Renters' Rights Bill: Second Reading",
          "AyeCount":2,"NoCount":1,
          "Ayes":[{"MemberId":4514,"Name":"Keir Starmer","Party":"Labour"},
                  {"MemberId":4356,"Name":"Angela Rayner","Party":"Labour"}],
          "Noes":[{"MemberId":1423,"Name":"Independent MP","Party":"Independent"}]}
        """
        let division = UKParliamentService.decodeDivisionDetail(Data(json.utf8))
        #expect(division?.memberVotes.count == 3)
        #expect(division?.ayeCount == 2)
        #expect(division?.noCount == 1)

        let ayes = division?.memberVotes.filter { $0.lobby == .aye } ?? []
        let noes = division?.memberVotes.filter { $0.lobby == .no } ?? []
        #expect(ayes.count == 2)
        #expect(noes.count == 1)
        #expect(ayes.first?.name == "Keir Starmer")
        #expect(ayes.first?.id == "4514")
        #expect(noes.first?.party == "Independent")
    }

    @Test func decodeDivisionDetailFallsBackTallyToLobbyCounts() {
        // No AyeCount/NoCount keys — the mapper should count the lobbies.
        let json = """
        {"DivisionId":99,"Date":null,"Title":null,
          "Ayes":[{"MemberId":1,"Name":"A","Party":"X"},{"MemberId":2,"Name":"B","Party":"X"}],
          "Noes":[{"MemberId":3,"Name":"C","Party":"Y"}]}
        """
        let division = UKParliamentService.decodeDivisionDetail(Data(json.utf8))
        #expect(division?.ayeCount == 2)
        #expect(division?.noCount == 1)
        #expect(division?.title == "Division 99")
        #expect(division?.date == nil)
    }

    @Test func decodeDivisionsReturnsEmptyOnGarbage() {
        #expect(UKParliamentService.decodeDivisions(Data("not json".utf8)).isEmpty)
    }

    // MARK: - UKParliamentDate

    @Test func parsesBareDate() {
        #expect(UKParliamentDate.parse("2024-05-20") != nil)
    }

    @Test func parsesTimezonelessTimestamp() {
        #expect(UKParliamentDate.parse("2024-05-20T13:14:15") != nil)
    }

    @Test func parsesFractionalSecondsTimestamp() {
        #expect(UKParliamentDate.parse("2024-05-20T13:14:15.123") != nil)
    }

    @Test func bareDateParsesToLondonMidnight() {
        // Two shapes of the same instant should agree.
        let bare = UKParliamentDate.parse("2024-05-20")
        let midnight = UKParliamentDate.parse("2024-05-20T00:00:00")
        #expect(bare == midnight)
    }

    @Test func returnsNilForEmptyAndGarbage() {
        #expect(UKParliamentDate.parse(nil) == nil)
        #expect(UKParliamentDate.parse("") == nil)
        #expect(UKParliamentDate.parse("not a date") == nil)
        #expect(UKParliamentDate.parse("20 May 2024") == nil)
    }
}
