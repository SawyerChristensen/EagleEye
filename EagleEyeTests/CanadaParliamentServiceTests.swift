//
//  CanadaParliamentServiceTests.swift
//  EagleEyeTests
//
//  Covers the wire-format decode + mapping path for each Parliament of Canada
//  data source (LEGISinfo bills JSON, the ourcommons.ca members / division-list /
//  per-division XML exports) plus the lenient `CanadaParliamentDate` parser,
//  using inline fixtures shaped like what the real endpoints return. Mirrors
//  `UKParliamentServiceTests`' structure.
//

import Testing
import Foundation
@testable import Politica

struct CanadaParliamentServiceTests {

    // MARK: - Bills (LEGISinfo `bills/json`)

    @Test func decodesBillListArray() {
        let json = """
        [
          {"NumberCode":"C-30","ShortTitle":"Economic Update Implementation Act",
            "LongTitle":"An Act to implement certain provisions of the spring economic update",
            "StatusName":"At second reading in the House of Commons",
            "ShortLegislativeSummary":"Implements tax measures from the spring update.",
            "SponsorPersonName":"Hon. Chrystia Freeland","OriginatingChamberName":"House of Commons",
            "IsGovernmentBill":true,"ReceivedRoyalAssent":false,
            "ParliamentNumber":45,"SessionNumber":1,"LatestBillEventDateTime":"2026-06-18T13:00:00"},
          {"NumberCode":"S-5","ShortTitle":null,
            "LongTitle":"An Act to amend the Strengthening Environmental Protection Act",
            "StatusName":"Royal assent received","ShortLegislativeSummary":"",
            "SponsorPersonName":null,"OriginatingChamberName":"Senate",
            "IsGovernmentBill":false,"ReceivedRoyalAssent":true,
            "ParliamentNumber":45,"SessionNumber":1,"LatestBillEventDateTime":"2025-04-28"}
        ]
        """
        let bills = CanadaParliamentService.decodeBills(Data(json.utf8))
        #expect(bills.count == 2)

        let cThirty = bills[0]
        #expect(cThirty.number == "C-30")
        #expect(cThirty.title == "Economic Update Implementation Act")
        #expect(cThirty.summary == "Implements tax measures from the spring update.")
        #expect(cThirty.status == "At second reading in the House of Commons")
        #expect(cThirty.sponsor == "Hon. Chrystia Freeland")
        #expect(cThirty.originatingChamber == .commons)
        #expect(cThirty.isGovernmentBill == true)
        #expect(cThirty.receivedRoyalAssent == false)
        #expect(cThirty.parliamentNumber == 45)
        #expect(cThirty.sessionNumber == 1)
        #expect(cThirty.lastEvent != nil)

        let sFive = bills[1]
        // No short title -> falls back to the long title.
        #expect(sFive.title == "An Act to amend the Strengthening Environmental Protection Act")
        // Empty summary string maps to nil, not "".
        #expect(sFive.summary == nil)
        #expect(sFive.sponsor == nil)
        #expect(sFive.originatingChamber == .senate)
        #expect(sFive.receivedRoyalAssent == true)
        #expect(sFive.lastEvent != nil)
    }

    @Test func decodeBillsDropsRowsWithNoNumberCode() {
        let json = """
        [
          {"NumberCode":null,"ShortTitle":"Ghost Bill","ParliamentNumber":45,"SessionNumber":1},
          {"NumberCode":"","ShortTitle":"Blank Bill","ParliamentNumber":45,"SessionNumber":1},
          {"NumberCode":"C-1","ShortTitle":"Real Bill","ParliamentNumber":45,"SessionNumber":1}
        ]
        """
        let bills = CanadaParliamentService.decodeBills(Data(json.utf8))
        #expect(bills.count == 1)
        #expect(bills[0].number == "C-1")
        #expect(bills[0].title == "Real Bill")
    }

    @Test func decodeBillsReturnsEmptyOnGarbage() {
        #expect(CanadaParliamentService.decodeBills(Data("not json".utf8)).isEmpty)
        // A bare object is not the array LEGISinfo returns.
        #expect(CanadaParliamentService.decodeBills(Data("{}".utf8)).isEmpty)
    }

    @Test func decodesBillDetailWithSummary() {
        let json = """
        [
          {"NumberCode":"C-30","ShortTitle":"Economic Update Implementation Act",
            "StatusName":"Royal assent received",
            "ShortLegislativeSummary":"The full legislative summary text.",
            "SponsorPersonName":"Hon. Chrystia Freeland","OriginatingChamberName":"House of Commons",
            "IsGovernmentBill":true,"ReceivedRoyalAssent":true,
            "ParliamentNumber":45,"SessionNumber":1,"LatestBillEventDateTime":"2026-06-20T15:30:00"}
        ]
        """
        let bill = CanadaParliamentService.decodeBillDetail(Data(json.utf8))
        #expect(bill?.number == "C-30")
        #expect(bill?.summary == "The full legislative summary text.")
        #expect(bill?.receivedRoyalAssent == true)
        #expect(bill?.parliamentNumber == 45)
    }

    @Test func decodeBillDetailReturnsNilOnGarbage() {
        #expect(CanadaParliamentService.decodeBillDetail(Data("[]".utf8)) == nil)
        #expect(CanadaParliamentService.decodeBillDetail(Data("{}".utf8)) == nil)
        #expect(CanadaParliamentService.decodeBillDetail(Data("not json".utf8)) == nil)
    }

    // MARK: - Members (ourcommons.ca roster XML)

    @Test func decodesMemberRosterXML() {
        let xml = """
        <ArrayOfMemberOfParliament>
          <MemberOfParliament>
            <PersonId>88849</PersonId>
            <PersonOfficialFirstName>Ziad</PersonOfficialFirstName>
            <PersonOfficialLastName>Aboultaif</PersonOfficialLastName>
            <ConstituencyName>Edmonton Manning</ConstituencyName>
            <ConstituencyProvinceTerritoryName>Alberta</ConstituencyProvinceTerritoryName>
            <CaucusShortName>Conservative</CaucusShortName>
            <FromDateTime>2025-04-28T00:00:00</FromDateTime>
          </MemberOfParliament>
          <MemberOfParliament>
            <PersonId>110</PersonId>
            <PersonOfficialFirstName>Kevin</PersonOfficialFirstName>
            <PersonOfficialLastName>Lamoureux</PersonOfficialLastName>
            <ConstituencyName>Winnipeg North</ConstituencyName>
            <ConstituencyProvinceTerritoryName>Manitoba</ConstituencyProvinceTerritoryName>
            <CaucusShortName></CaucusShortName>
            <FromDateTime></FromDateTime>
          </MemberOfParliament>
        </ArrayOfMemberOfParliament>
        """
        let members = CanadaParliamentService.decodeMembers(Data(xml.utf8))
        #expect(members.count == 2)

        let first = members[0]
        #expect(first.name == "Ziad Aboultaif")
        #expect(first.party == "Conservative")
        #expect(first.chamber == .commons)
        #expect(first.constituency == "Edmonton Manning")
        #expect(first.province == "Alberta")
        #expect(first.membershipStart != nil)
        #expect(first.parliamentID == 88849)

        let second = members[1]
        // A blank caucus falls back to "Independent" rather than dropping the row.
        #expect(second.party == "Independent")
        #expect(second.membershipStart == nil)
    }

    @Test func decodeMembersDropsRowsWithNoName() {
        let xml = """
        <ArrayOfMemberOfParliament>
          <MemberOfParliament>
            <PersonId>1</PersonId>
            <PersonOfficialFirstName></PersonOfficialFirstName>
            <PersonOfficialLastName></PersonOfficialLastName>
            <CaucusShortName>Liberal</CaucusShortName>
          </MemberOfParliament>
          <MemberOfParliament>
            <PersonId>2</PersonId>
            <PersonOfficialFirstName>Real</PersonOfficialFirstName>
            <PersonOfficialLastName>Member</PersonOfficialLastName>
            <CaucusShortName>Liberal</CaucusShortName>
          </MemberOfParliament>
        </ArrayOfMemberOfParliament>
        """
        let members = CanadaParliamentService.decodeMembers(Data(xml.utf8))
        #expect(members.count == 1)
        #expect(members[0].name == "Real Member")
    }

    @Test func decodeMembersReturnsEmptyOnGarbage() {
        #expect(CanadaParliamentService.decodeMembers(Data("not xml".utf8)).isEmpty)
    }

    // MARK: - Divisions (ourcommons.ca vote-list XML)

    @Test func decodesDivisionListXML() {
        let xml = """
        <ArrayOfVote>
          <Vote>
            <DecisionDivisionNumber>928</DecisionDivisionNumber>
            <ParliamentNumber>45</ParliamentNumber>
            <SessionNumber>1</SessionNumber>
            <DecisionDivisionSubject>3rd reading of Bill C-30</DecisionDivisionSubject>
            <DecisionResultName>Agreed To</DecisionResultName>
            <DecisionEventDateTime>2026-06-18T18:30:00</DecisionEventDateTime>
            <DecisionDivisionNumberOfYeas>166</DecisionDivisionNumberOfYeas>
            <DecisionDivisionNumberOfNays>159</DecisionDivisionNumberOfNays>
            <DecisionDivisionNumberOfPaired>2</DecisionDivisionNumberOfPaired>
            <BillNumberCode>C-30</BillNumberCode>
          </Vote>
          <Vote>
            <DecisionDivisionNumber>927</DecisionDivisionNumber>
            <ParliamentNumber>45</ParliamentNumber>
            <SessionNumber>1</SessionNumber>
            <DecisionDivisionSubject></DecisionDivisionSubject>
            <DecisionResultName>Negatived</DecisionResultName>
            <DecisionEventDateTime>2026-06-17T14:00:00</DecisionEventDateTime>
            <DecisionDivisionNumberOfYeas>120</DecisionDivisionNumberOfYeas>
            <DecisionDivisionNumberOfNays>200</DecisionDivisionNumberOfNays>
            <DecisionDivisionNumberOfPaired>0</DecisionDivisionNumberOfPaired>
            <BillNumberCode></BillNumberCode>
          </Vote>
        </ArrayOfVote>
        """
        let votes = CanadaParliamentService.decodeVotes(Data(xml.utf8))
        #expect(votes.count == 2)

        let agreed = votes[0]
        #expect(agreed.number == 928)
        #expect(agreed.parliamentNumber == 45)
        #expect(agreed.sessionNumber == 1)
        #expect(agreed.subject == "3rd reading of Bill C-30")
        #expect(agreed.result == "Agreed To")
        #expect(agreed.date != nil)
        #expect(agreed.yeas == 166)
        #expect(agreed.nays == 159)
        #expect(agreed.paired == 2)
        #expect(agreed.relatedBillNumber == "C-30")
        #expect(agreed.passed == true)
        #expect(agreed.memberVotes.isEmpty)

        let negatived = votes[1]
        // Empty subject falls back to "Division <n>".
        #expect(negatived.subject == "Division 927")
        #expect(negatived.relatedBillNumber == nil)
        #expect(negatived.passed == false)
    }

    @Test func decodeVotesDropsRowsWithNonNumericNumber() {
        let xml = """
        <ArrayOfVote>
          <Vote>
            <DecisionDivisionNumber>not-a-number</DecisionDivisionNumber>
            <DecisionDivisionSubject>Bad row</DecisionDivisionSubject>
          </Vote>
          <Vote>
            <DecisionDivisionNumber>42</DecisionDivisionNumber>
            <DecisionDivisionSubject>Good row</DecisionDivisionSubject>
          </Vote>
        </ArrayOfVote>
        """
        let votes = CanadaParliamentService.decodeVotes(Data(xml.utf8))
        #expect(votes.count == 1)
        #expect(votes[0].number == 42)
    }

    @Test func decodeVotesReturnsEmptyOnGarbage() {
        #expect(CanadaParliamentService.decodeVotes(Data("not xml".utf8)).isEmpty)
    }

    // MARK: - Division detail (ourcommons.ca per-division XML)

    @Test func decodesDivisionDetailXML() {
        let xml = """
        <ArrayOfVoteParticipant>
          <VoteParticipant>
            <PersonId>88849</PersonId>
            <PersonOfficialFirstName>Ziad</PersonOfficialFirstName>
            <PersonOfficialLastName>Aboultaif</PersonOfficialLastName>
            <CaucusShortName>Conservative</CaucusShortName>
            <ConstituencyName>Edmonton Manning</ConstituencyName>
            <VoteValueName>Yea</VoteValueName>
          </VoteParticipant>
          <VoteParticipant>
            <PersonId>110</PersonId>
            <PersonOfficialFirstName>Kevin</PersonOfficialFirstName>
            <PersonOfficialLastName>Lamoureux</PersonOfficialLastName>
            <CaucusShortName>Liberal</CaucusShortName>
            <ConstituencyName>Winnipeg North</ConstituencyName>
            <VoteValueName>Nay</VoteValueName>
          </VoteParticipant>
          <VoteParticipant>
            <PersonId>500</PersonId>
            <PersonOfficialFirstName>Elizabeth</PersonOfficialFirstName>
            <PersonOfficialLastName>May</PersonOfficialLastName>
            <CaucusShortName></CaucusShortName>
            <ConstituencyName>Saanich—Gulf Islands</ConstituencyName>
            <VoteValueName>Didn't Vote</VoteValueName>
          </VoteParticipant>
        </ArrayOfVoteParticipant>
        """
        let memberVotes = CanadaParliamentService.decodeVoteDetail(Data(xml.utf8))
        #expect(memberVotes.count == 3)

        let yea = memberVotes[0]
        #expect(yea.id == "88849")
        #expect(yea.name == "Ziad Aboultaif")
        #expect(yea.party == "Conservative")
        #expect(yea.constituency == "Edmonton Manning")
        #expect(yea.position == .yea)

        #expect(memberVotes[1].position == .nay)

        let other = memberVotes[2]
        // Blank caucus -> "Independent"; unrecognized vote value -> .paired.
        #expect(other.party == "Independent")
        #expect(other.position == .paired)
    }

    @Test func decodeVoteDetailDropsParticipantsWithNoName() {
        let xml = """
        <ArrayOfVoteParticipant>
          <VoteParticipant>
            <PersonId>1</PersonId>
            <PersonOfficialFirstName></PersonOfficialFirstName>
            <PersonOfficialLastName></PersonOfficialLastName>
            <VoteValueName>Yea</VoteValueName>
          </VoteParticipant>
          <VoteParticipant>
            <PersonId>2</PersonId>
            <PersonOfficialFirstName>Real</PersonOfficialFirstName>
            <PersonOfficialLastName>Member</PersonOfficialLastName>
            <VoteValueName>Yea</VoteValueName>
          </VoteParticipant>
        </ArrayOfVoteParticipant>
        """
        let memberVotes = CanadaParliamentService.decodeVoteDetail(Data(xml.utf8))
        #expect(memberVotes.count == 1)
        #expect(memberVotes[0].name == "Real Member")
    }

    @Test func decodeVoteDetailReturnsEmptyOnGarbage() {
        #expect(CanadaParliamentService.decodeVoteDetail(Data("not xml".utf8)).isEmpty)
    }

    // MARK: - CanadaParliamentDate

    @Test func parsesBareDate() {
        #expect(CanadaParliamentDate.parse("2025-04-28") != nil)
    }

    @Test func parsesTimezonelessTimestamp() {
        #expect(CanadaParliamentDate.parse("2026-06-18T13:00:00") != nil)
    }

    @Test func parsesFractionalSecondsTimestamp() {
        #expect(CanadaParliamentDate.parse("2026-06-18T13:00:00.123") != nil)
    }

    @Test func bareDateParsesToTorontoMidnight() {
        let bare = CanadaParliamentDate.parse("2026-06-18")
        let midnight = CanadaParliamentDate.parse("2026-06-18T00:00:00")
        #expect(bare == midnight)
    }

    @Test func returnsNilForEmptyAndGarbage() {
        #expect(CanadaParliamentDate.parse(nil) == nil)
        #expect(CanadaParliamentDate.parse("") == nil)
        #expect(CanadaParliamentDate.parse("not a date") == nil)
        #expect(CanadaParliamentDate.parse("18 June 2026") == nil)
    }
}
