//
//  OireachtasServiceTests.swift
//  EagleEyeTests
//
//  Covers the wire-format decode + mapping path for each Oireachtas Open Data
//  API endpoint (`/members` / `/legislation` / `/divisions`) plus the lenient
//  `OireachtasDate` parser, using inline fixtures shaped like what the real
//  `api.oireachtas.ie` endpoints return (camelCase keys, a
//  `{results:[{<kind>:{…}}]}` envelope). Mirrors `UKParliamentServiceTests` /
//  `CanadaParliamentServiceTests`' fixture style.
//

import Testing
import Foundation
@testable import Politica

struct OireachtasServiceTests {

    // MARK: - Members (`/members`)

    @Test func decodesMemberPage() {
        let json = """
        {"results":[
          {"member":{"fullName":"Grace Boland","memberCode":"Grace-Boland.D.2024-11-29",
            "memberships":[{"membership":{
              "house":{"houseCode":"dail","houseNo":"34"},
              "parties":[{"party":{"showAs":"Fine Gael"}}],
              "represents":[{"represent":{"showAs":"Dublin Fingal West","representType":"constituency"}}],
              "dateRange":{"start":"2024-11-29","end":null}}}]}},
          {"member":{"fullName":"","memberCode":"x","memberships":[]}}
        ]}
        """
        let members = OireachtasService.decodeMembers(Data(json.utf8), house: .dail, term: 34)
        #expect(members.count == 1)

        let td = members[0]
        #expect(td.name == "Grace Boland")
        #expect(td.party == "Fine Gael")
        #expect(td.house == .dail)
        #expect(td.constituency == "Dublin Fingal West")
        #expect(td.membershipStart != nil)
        #expect(td.memberCode == "Grace-Boland.D.2024-11-29")
    }

    @Test func decodeMembersDropsSenatorConstituencyAndFallsBackParty() {
        let json = """
        {"results":[
          {"member":{"fullName":"Alice Senator","memberCode":"Alice-Senator.S.2025",
            "memberships":[{"membership":{
              "house":{"houseCode":"seanad","houseNo":"27"},
              "parties":[],
              "represents":[{"represent":{"showAs":"Industrial and Commercial Panel","representType":"panel"}}],
              "dateRange":{"start":"2025-01-30","end":null}}}]}}
        ]}
        """
        let members = OireachtasService.decodeMembers(Data(json.utf8), house: .seanad, term: 27)
        #expect(members.count == 1)
        #expect(members[0].house == .seanad)
        // Senators sit for no geographic seat.
        #expect(members[0].constituency == nil)
        // Missing party falls back rather than dropping the row.
        #expect(members[0].party == "Independent")
    }

    @Test func decodeMembersReturnsEmptyOnGarbage() {
        #expect(OireachtasService.decodeMembers(Data("not json".utf8), house: .dail, term: 34).isEmpty)
    }

    // MARK: - Bills (`/legislation`)

    @Test func decodesBillListPage() {
        let json = """
        {"results":[
          {"bill":{"billNo":"82","billYear":"2026","shortTitleEn":"Railway Safety Bill 2026",
            "longTitleEn":"<p>An Act to make provision for railway safety.</p>","status":"Current",
            "source":"Government","lastUpdated":"2026-07-24T09:18:16.060000+00:00","act":null,
            "originHouse":{"showAs":"Dáil Éireann"},
            "mostRecentStage":{"event":{"showAs":"Committee Stage"}},
            "sponsors":[{"sponsor":{"isPrimary":true,"by":{"showAs":"Minister for Transport"}}}]}},
          {"bill":{"billNo":"","billYear":"2026","shortTitleEn":"No number"}}
        ]}
        """
        let bills = OireachtasService.decodeBills(Data(json.utf8))
        #expect(bills.count == 1)

        let bill = bills[0]
        #expect(bill.billNo == "82")
        #expect(bill.billYear == "2026")
        #expect(bill.number == "82 of 2026")
        #expect(bill.title == "Railway Safety Bill 2026")
        #expect(bill.summary == "An Act to make provision for railway safety.")
        #expect(bill.status == "Current")
        #expect(bill.currentStage == "Committee Stage")
        #expect(bill.sponsor == "Minister for Transport")
        #expect(bill.source == "Government")
        #expect(bill.originatingHouse == .dail)
        #expect(bill.isEnacted == false)
        #expect(bill.lastUpdated != nil)
    }

    @Test func decodesEnactedBillWithNoLongTitle() {
        let json = """
        {"results":[
          {"bill":{"billNo":"5","billYear":"2025","shortTitleEn":"Finance Act 2025","longTitleEn":"",
            "status":"Enacted","act":{"uri":"https://data.oireachtas.ie/akn/act"},
            "originHouse":{"showAs":"Seanad Éireann"},"sponsors":[]}}
        ]}
        """
        let bill = OireachtasService.decodeBills(Data(json.utf8)).first
        #expect(bill?.title == "Finance Act 2025")
        // An empty long title maps to no summary rather than an empty string.
        #expect(bill?.summary == nil)
        #expect(bill?.isEnacted == true)
        #expect(bill?.originatingHouse == .seanad)
    }

    @Test func decodesBillDetail() {
        let json = """
        {"results":[
          {"bill":{"billNo":"82","billYear":"2026","shortTitleEn":"Railway Safety Bill 2026",
            "longTitleEn":"<p>An Act to make provision for railway safety, and for connected purposes.</p>",
            "status":"Current","originHouse":{"showAs":"Dáil Éireann"}}}
        ]}
        """
        let bill = OireachtasService.decodeBillDetail(Data(json.utf8))
        #expect(bill?.number == "82 of 2026")
        #expect(bill?.summary == "An Act to make provision for railway safety, and for connected purposes.")
    }

    @Test func decodeBillDetailReturnsNilWhenEmptyOrGarbage() {
        #expect(OireachtasService.decodeBillDetail(Data(#"{"results":[]}"#.utf8)) == nil)
        #expect(OireachtasService.decodeBillDetail(Data("not json".utf8)) == nil)
    }

    @Test func decodeBillsReturnsEmptyOnGarbage() {
        #expect(OireachtasService.decodeBills(Data("not json".utf8)).isEmpty)
    }

    // MARK: - Divisions (`/divisions`)

    @Test func decodesDivisionPageWithMemberTallies() {
        let json = """
        {"results":[
          {"division":{"voteId":"vote_190","date":"2026-07-16",
            "datetime":"2026-07-16T18:30:00+01:00","isBill":true,"outcome":"Carried",
            "house":{"houseCode":"dail","houseNo":"34"},
            "subject":{"showAs":"That the Bill be now read a second time. "},
            "tallies":{
              "taVotes":{"tally":2,"members":[
                {"member":{"showAs":"Boland, Grace.","memberCode":"Grace-Boland.D.2024-11-29"}},
                {"member":{"showAs":"Murphy, Paul.","memberCode":"Paul-Murphy.D.2016"}}]},
              "nilVotes":{"tally":1,"members":[
                {"member":{"showAs":"Ó Snodaigh, Aengus.","memberCode":"Aengus-OSnodaigh.D.2002"}}]},
              "staonVotes":{"tally":0,"members":[]}}}}
        ]}
        """
        let divisions = OireachtasService.decodeDivisions(Data(json.utf8))
        #expect(divisions.count == 1)

        let division = divisions[0]
        #expect(division.voteID == "vote_190")
        #expect(division.house == .dail)
        #expect(division.houseNumber == "34")
        #expect(division.subject == "That the Bill be now read a second time.")
        #expect(division.outcome == "Carried")
        #expect(division.date != nil)
        #expect(division.taCount == 2)
        #expect(division.nilCount == 1)
        #expect(division.staonCount == 0)
        #expect(division.isBill == true)
        #expect(division.passed == true)
        #expect(division.memberVotes.count == 3)

        let yes = division.memberVotes.filter { $0.position == .yes }
        #expect(yes.count == 2)
        #expect(yes.first?.name == "Boland, Grace.")
        #expect(yes.first?.id == "Grace-Boland.D.2024-11-29")
        #expect(division.memberVotes.first { $0.position == .no }?.name == "Ó Snodaigh, Aengus.")
    }

    @Test func decodeDivisionFallsBackCountsAndDefaults() {
        // No `voteId` / `subject` / `datetime` / `tally` keys — the mapper should
        // supply defaults and count the member arrays.
        let json = """
        {"results":[
          {"division":{"date":"2026-01-01","house":{"houseCode":"seanad","houseNo":"27"},
            "tallies":{
              "taVotes":{"members":[{"member":{"showAs":"A"}}]},
              "nilVotes":{"members":[{"member":{"showAs":"B"}},{"member":{"showAs":"C"}}]}}}}
        ]}
        """
        let division = OireachtasService.decodeDivisions(Data(json.utf8))[0]
        #expect(division.voteID == "division")
        #expect(division.house == .seanad)
        #expect(division.subject == "Division")
        #expect(division.date != nil)
        #expect(division.taCount == 1)
        #expect(division.nilCount == 2)
        #expect(division.staonCount == 0)
        #expect(division.isBill == false)
        // No outcome text → falls back to comparing the tallies.
        #expect(division.passed == false)
        // A member with no code keys off its name instead.
        #expect(division.memberVotes.first?.id == "A")
    }

    @Test func decodeDivisionsReturnsEmptyOnGarbage() {
        #expect(OireachtasService.decodeDivisions(Data("not json".utf8)).isEmpty)
    }

    // MARK: - OireachtasDate

    @Test func parsesBareDate() {
        #expect(OireachtasDate.parse("2026-07-16") != nil)
    }

    @Test func parsesOffsetTimestamp() {
        #expect(OireachtasDate.parse("2026-07-16T18:30:00+00:00") != nil)
    }

    @Test func parsesFractionalSecondsOffsetTimestamp() {
        #expect(OireachtasDate.parse("2026-07-16T18:30:00.123+00:00") != nil)
        // The shape the API actually emits — six fractional digits.
        #expect(OireachtasDate.parse("2026-07-24T09:18:16.060000+00:00") != nil)
    }

    @Test func returnsNilForEmptyAndGarbage() {
        #expect(OireachtasDate.parse(nil) == nil)
        #expect(OireachtasDate.parse("") == nil)
        #expect(OireachtasDate.parse("not a date") == nil)
        #expect(OireachtasDate.parse("16 July 2026") == nil)
    }
}
