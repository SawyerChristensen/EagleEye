//
//  CongressServiceWireFormatTests.swift
//  EagleEyeTests
//
//  Covers the Congress.gov wire-format decode + mapping path for each endpoint
//  the app consumes (`/member` roster, `/bill` list, `/bill/{…}` detail,
//  `/house-vote/.../members` roll call) plus the two shared date formatters
//  (`billDateFormatter` / `voteDateFormatter`), using inline fixtures shaped
//  like what the real endpoints return. Mirrors `UKParliamentServiceTests` /
//  `HistoricalStockPriceServiceTests`' fixture style.
//

import Testing
import Foundation
@testable import Politica

struct CongressServiceWireFormatTests {

    // MARK: - Member roster (`/member/congress/{congress}/{state}`)

    @Test func decodesMemberRosterPage() {
        let json = """
        {"members":[
          {"bioguideId":"P000197","name":"Pelosi, Nancy","partyName":"Democratic",
           "state":"California","district":11,
           "depiction":{"imageUrl":"https://www.congress.gov/img/member/p000197.jpg","attribution":"Congress"},
           "terms":{"item":[
             {"chamber":"House of Representatives","startYear":1987,"endYear":1989},
             {"chamber":"House of Representatives","startYear":2023,"endYear":2025}]}},
          {"bioguideId":"T000250","name":"Thune, John","partyName":"Republican",
           "state":"South Dakota","district":null,"depiction":null,
           "terms":{"item":[{"chamber":"Senate","startYear":2005,"endYear":2011}]}}
        ]}
        """
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 2)

        let house = members[0]
        // "Pelosi, Nancy" (inverted order) -> "Nancy Pelosi".
        #expect(house.name == "Nancy Pelosi")
        #expect(house.party == .democrat)
        #expect(house.office == .representative)
        #expect(house.state == "California")
        #expect(house.district == 11)
        #expect(house.bioguideID == "P000197")
        #expect(house.portraitURL != nil)
        // tenureStart is Jan 1 of the earliest term year.
        #expect(Calendar.current.component(.year, from: house.tenureStart) == 1987)

        let senator = members[1]
        #expect(senator.name == "John Thune")
        #expect(senator.party == .republican)
        #expect(senator.office == .senator)
        #expect(senator.district == nil)
        #expect(senator.portraitURL == nil)
    }

    @Test func decodeMembersMapsPartyAndInfersChamberWithoutTerms() {
        let json = """
        {"members":[
          {"bioguideId":"S000033","name":"Sanders, Bernard","partyName":"Independent",
           "state":"Vermont","district":null,"depiction":null,"terms":null},
          {"bioguideId":"X000001","name":"Madison James","partyName":null,
           "state":"Virginia","district":4,"depiction":null,"terms":null}
        ]}
        """
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 2)

        // No terms + no district -> chamber falls back to Senate.
        #expect(members[0].party == .independent)
        #expect(members[0].office == .senator)

        // Name without an inverted-order comma is left as-is; unknown party ->
        // independent; a district present -> House.
        #expect(members[1].name == "Madison James")
        #expect(members[1].party == .independent)
        #expect(members[1].office == .representative)
        #expect(members[1].district == 4)
    }

    @Test func decodeMembersKeepsAGenerationalSuffixTrailingTheName() {
        let json = """
        {"members":[
          {"bioguideId":"B000490","name":"Bishop, Sanford D., Jr.","partyName":"Democratic",
           "state":"Georgia","district":2,"depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":1993,"endYear":1995}]}},
          {"bioguideId":"K000383","name":"King, Angus S., Jr.","partyName":"Independent",
           "state":"Maine","district":null,"depiction":null,
           "terms":{"item":[{"chamber":"Senate","startYear":2013,"endYear":2019}]}}
        ]}
        """
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 2)
        // Old first-comma-only split produced "Sanford D., Jr. Bishop".
        #expect(members[0].name == "Sanford D. Bishop, Jr.")
        #expect(members[1].name == "Angus S. King, Jr.")
    }

    @Test func decodeMembersLiftsASpaceJoinedGenerationalSuffix() {
        // Congress.gov's live `/member` roster gives Rep. Randy Weber's name as
        // "Weber, Randy K. Sr." — the suffix space-joined onto the given names,
        // not after a second comma. The comma split alone reordered that to
        // "Randy K. Sr. Weber", stranding the surname mid-name.
        let json = """
        {"members":[
          {"bioguideId":"W000814","name":"Weber, Randy K. Sr.","partyName":"Republican",
           "state":"Texas","district":14,"depiction":null,
           "terms":{"item":[{"chamber":"House of Representatives","startYear":2013,"endYear":2015}]}}
        ]}
        """
        let members = CongressService.decodeMembers(Data(json.utf8))
        #expect(members.count == 1)
        #expect(members[0].name == "Randy K. Weber, Sr.")
    }

    @Test func decodeMembersReturnsEmptyOnGarbage() {
        #expect(CongressService.decodeMembers(Data("not json".utf8)).isEmpty)
        #expect(CongressService.decodeMembers(Data("{}".utf8)).isEmpty)
    }

    // MARK: - Bill list (`/bill/{congress}`)

    @Test func decodesBillListPage() {
        let json = """
        {"bills":[
          {"congress":119,"type":"HR","number":"1","title":"Lower Energy Costs Act",
           "originChamber":"House",
           "latestAction":{"actionDate":"2026-02-24","text":"Passed House by recorded vote."}},
          {"congress":119,"type":"S","number":"47","title":"Restoring Faith in Government Act",
           "originChamber":"Senate",
           "latestAction":{"actionDate":"2026-01-15","text":"Read twice and referred to the Committee on the Judiciary."}},
          {"congress":119,"type":"HR","number":"99","title":"","originChamber":"House","latestAction":null}
        ]}
        """
        let bills = CongressService.decodeBills(Data(json.utf8))
        // The empty-title row is dropped by `Bill(dto:)`.
        #expect(bills.count == 2)

        let energy = bills[0]
        #expect(energy.title == "Lower Energy Costs Act — H.R. 1")
        #expect(energy.chamber == .house)
        #expect(energy.status == .passedHouse)
        #expect(energy.summary == "Passed House by recorded vote.")
        #expect(energy.congress == 119)
        #expect(energy.billType == "HR")
        #expect(energy.billNumber == "1")
        #expect(energy.failedChamber == nil)
        // "yyyy-MM-dd" action date is parsed through `billDateFormatter`.
        #expect(energy.latestActionDate == CongressWireDate.parseActionDate("2026-02-24"))

        let faith = bills[1]
        #expect(faith.chamber == .senate)
        #expect(faith.status == .inCommittee)
        #expect(faith.summary == "Read twice and referred to the Committee on the Judiciary.")
    }

    @Test func decodeBillsFallsBackWhenActionDateMissing() {
        let json = """
        {"bills":[
          {"congress":119,"type":"HRES","number":"5","title":"Establishing the rules of the House",
           "originChamber":"House","latestAction":{"actionDate":null,"text":"Agreed to in House."}}
        ]}
        """
        let bills = CongressService.decodeBills(Data(json.utf8))
        #expect(bills.count == 1)
        // No parseable date -> falls back to "now".
        #expect(abs(bills[0].latestActionDate.timeIntervalSinceNow) < 5)
        #expect(bills[0].status == .passedHouse)
    }

    @Test func decodeBillsReturnsEmptyOnGarbage() {
        #expect(CongressService.decodeBills(Data("not json".utf8)).isEmpty)
        #expect(CongressService.decodeBills(Data("{}".utf8)).isEmpty)
    }

    // MARK: - Bill detail (`/bill/{congress}/{type}/{number}`)

    @Test func decodesBillDetailRecord() {
        let json = """
        {"bill":{"congress":119,"type":"HRES","number":"12",
          "title":"Providing for consideration of the bill H.R. 1",
          "originChamber":"House",
          "latestAction":{"actionDate":"2026-03-01","text":"Agreed to in House."}}}
        """
        let bill = CongressService.decodeBillDetail(Data(json.utf8))
        #expect(bill != nil)
        #expect(bill?.title == "Providing for consideration of the bill H.R. 1 — H.Res. 12")
        #expect(bill?.chamber == .house)
        #expect(bill?.status == .passedHouse)
        #expect(bill?.congress == 119)
        #expect(bill?.latestActionDate == CongressWireDate.parseActionDate("2026-03-01"))
    }

    @Test func decodeBillDetailReturnsNilOnGarbage() {
        #expect(CongressService.decodeBillDetail(Data("{}".utf8)) == nil)
        #expect(CongressService.decodeBillDetail(Data("not json".utf8)) == nil)
        // Present but empty title -> `Bill(dto:)` returns nil.
        #expect(CongressService.decodeBillDetail(Data("""
        {"bill":{"congress":119,"type":"HR","number":"1","title":""}}
        """.utf8)) == nil)
    }

    // MARK: - Roll-call vote (`/house-vote/{congress}/{session}/{roll}/members`)

    @Test func decodesRollCallMemberVotes() {
        let json = """
        {"houseRollCallVoteMemberVotes":{
          "voteQuestion":"On Passage",
          "result":"Passed",
          "startDate":"2026-02-24T14:18:00-05:00",
          "results":[
            {"bioguideID":"P000197","firstName":"Nancy","lastName":"Pelosi","voteParty":"D","voteState":"CA","voteCast":"Yea"},
            {"bioguideID":"S001234","firstName":"Sample","lastName":"Member","voteParty":"R","voteState":"TX","voteCast":"Nay"},
            {"bioguideID":"X000001","firstName":null,"lastName":null,"voteParty":"I","voteState":"VT","voteCast":"Present"},
            {"bioguideID":"Y000002","firstName":"No","lastName":"Show","voteParty":"D","voteState":"NY","voteCast":"Not Voting"}
          ]}}
        """
        let tally = CongressService.decodeRollCallVote(Data(json.utf8))
        #expect(tally != nil)
        #expect(tally?.chamber == .house)
        #expect(tally?.question == "On Passage")
        #expect(tally?.result == "Passed")
        // ISO-8601 timestamp with offset is parsed through `voteDateFormatter`.
        #expect(tally?.date == CongressWireDate.parseVoteTimestamp("2026-02-24T14:18:00-05:00"))
        #expect(tally?.date != nil)

        #expect(tally?.total == 4)
        #expect(tally?.yea == 1)
        #expect(tally?.nay == 1)
        #expect(tally?.present == 1)
        #expect(tally?.notVoting == 1)

        let votes = tally?.memberVotes ?? []
        #expect(votes.first?.id == "P000197")
        #expect(votes.first?.name == "Nancy Pelosi")
        #expect(votes.first?.party == .democrat)
        #expect(votes.first?.state == "CA")
        #expect(votes.first?.position == .yea)
        #expect(votes[1].party == .republican)
        // Both names nil -> falls back to the Bioguide ID.
        #expect(votes[2].name == "X000001")
        #expect(votes[2].party == .independent)
    }

    @Test func decodeRollCallVoteReturnsNilOnEmptyOrGarbage() {
        #expect(CongressService.decodeRollCallVote(Data("not json".utf8)) == nil)
        // Well-formed but no members recorded -> nil rather than an empty tally.
        let empty = """
        {"houseRollCallVoteMemberVotes":{"voteQuestion":"On Passage","result":"Failed","startDate":null,"results":[]}}
        """
        #expect(CongressService.decodeRollCallVote(Data(empty.utf8)) == nil)
    }

    // MARK: - Date formatters

    @Test func parsesActionDate() {
        #expect(CongressWireDate.parseActionDate("2026-02-24") != nil)
    }

    @Test func actionDateReturnsNilForEmptyAndGarbage() {
        #expect(CongressWireDate.parseActionDate(nil) == nil)
        #expect(CongressWireDate.parseActionDate("") == nil)
        #expect(CongressWireDate.parseActionDate("not a date") == nil)
        // A full timestamp isn't the "yyyy-MM-dd" shape this formatter expects.
        #expect(CongressWireDate.parseActionDate("2026-02-24T14:18:00-05:00") == nil)
    }

    @Test func parsesVoteTimestamp() {
        #expect(CongressWireDate.parseVoteTimestamp("2026-02-24T14:18:00-05:00") != nil)
        #expect(CongressWireDate.parseVoteTimestamp("2026-02-24T19:18:00Z") != nil)
    }

    @Test func voteTimestampReturnsNilForEmptyAndGarbage() {
        #expect(CongressWireDate.parseVoteTimestamp(nil) == nil)
        #expect(CongressWireDate.parseVoteTimestamp("") == nil)
        #expect(CongressWireDate.parseVoteTimestamp("garbage") == nil)
        // A bare date has no time component for the ISO-8601 parser.
        #expect(CongressWireDate.parseVoteTimestamp("2026-02-24") == nil)
    }
}
