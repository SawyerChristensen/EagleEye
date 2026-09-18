//
//  BillSponsorshipTests.swift
//  EagleEyeTests
//
//  Pins `BillSponsorship.make` against the shape of Congress.gov's bill-detail
//  and cosponsors payloads (modeled on H.R. 5334, 119th): names are rebuilt
//  from their parts rather than the roster-style `fullName`, withdrawn
//  cosponsors and entries without a Bioguide ID drop out, the count never
//  under-reports, the newest CBO estimate wins, party split / bipartisanship
//  and the sponsor-vs-cosponsor role lookup are right, and both payloads decode.
//

import Testing
import Foundation
@testable import Politica

struct BillSponsorshipTests {

    private static let detailJSON = """
    {"bill":{
      "sponsors":[{"bioguideId":"P000613","district":19,"firstName":"Jimmy","lastName":"Panetta","fullName":"Rep. Panetta, Jimmy [D-CA-19]","party":"D","state":"CA"}],
      "cosponsors":{"count":4,"countIncludingWithdrawnCosponsors":5},
      "introducedDate":"2025-09-11",
      "legislationUrl":"https://www.congress.gov/bill/119th-congress/house-bill/5334",
      "cboCostEstimates":[
        {"pubDate":"2026-01-02T00:00:00Z","url":"https://www.cbo.gov/publication/1"},
        {"pubDate":"2026-04-24T19:09:00Z","url":"https://www.cbo.gov/publication/62382"}
      ]
    }}
    """

    private static let cosponsorsJSON = """
    {"cosponsors":[
      {"bioguideId":"F000466","district":1,"firstName":"Brian","lastName":"Fitzpatrick","fullName":"Rep. Fitzpatrick, Brian K. [R-PA-1]","isOriginalCosponsor":true,"party":"R","state":"PA"},
      {"bioguideId":"B001278","district":1,"firstName":"Suzanne","lastName":"Bonamici","isOriginalCosponsor":false,"party":"D","state":"OR"},
      {"bioguideId":"K000383","firstName":"Angus","lastName":"King","party":"I","state":"ME"},
      {"bioguideId":"W000001","firstName":"With","lastName":"Drawn","party":"D","state":"NY","sponsorshipWithdrawnDate":"2026-02-01"},
      {"firstName":"No","lastName":"Identifier","party":"D","state":"NY"}
    ]}
    """

    private func makeSponsorship() throws -> BillSponsorship {
        let detail = try JSONDecoder().decode(BillSponsorshipDetailResponse.self, from: Data(Self.detailJSON.utf8))
        let cosponsors = try JSONDecoder().decode(BillCosponsorsResponse.self, from: Data(Self.cosponsorsJSON.utf8))
        return BillSponsorship.make(detail: detail.bill, cosponsors: cosponsors.cosponsors)
    }

    @Test func sponsorIsNamedFromItsPartsNotTheRosterString() throws {
        let sponsor = try #require(makeSponsorship().sponsors.first)
        #expect(sponsor.name == "Jimmy Panetta")
        #expect(sponsor.party == .democrat)
        #expect(sponsor.tag == "D-CA-19")
    }

    @Test func withdrawnAndUnidentifiedCosponsorsDropOut() throws {
        let sponsorship = try makeSponsorship()
        #expect(sponsorship.cosponsors.map(\.name) == ["Angus King", "Brian Fitzpatrick", "Suzanne Bonamici"])
        #expect(sponsorship.cosponsors.first { $0.name == "Brian Fitzpatrick" }?.isOriginalCosponsor == true)
        // A senator has no district, so the tag stops at the state.
        #expect(sponsorship.cosponsors.first { $0.name == "Angus King" }?.tag == "I-ME")
    }

    @Test func countNeverUnderReports() throws {
        // Congress.gov says 4; only 3 usable rows arrived — keep the larger.
        #expect(try makeSponsorship().cosponsorCount == 4)
    }

    @Test func partySplitAndBipartisanship() throws {
        let sponsorship = try makeSponsorship()
        #expect(sponsorship.cosponsorCount(of: .democrat) == 1)
        #expect(sponsorship.cosponsorCount(of: .republican) == 1)
        #expect(sponsorship.cosponsorCount(of: .independent) == 1)
        #expect(sponsorship.isBipartisan)

        let oneParty = BillSponsorship(
            sponsors: sponsorship.sponsors,
            cosponsors: sponsorship.cosponsors.filter { $0.party == .democrat },
            cosponsorCount: 1, introducedDate: nil, congressGovURL: nil, costEstimateURL: nil
        )
        #expect(!oneParty.isBipartisan)

        // A Democrat plus an independent is not both major parties.
        let withIndependent = BillSponsorship(
            sponsors: sponsorship.sponsors,
            cosponsors: sponsorship.cosponsors.filter { $0.party != .republican },
            cosponsorCount: 2, introducedDate: nil, congressGovURL: nil, costEstimateURL: nil
        )
        #expect(!withIndependent.isBipartisan)
    }

    @Test func roleLookupDistinguishesSponsorFromCosponsor() throws {
        let sponsorship = try makeSponsorship()
        #expect(sponsorship.role(ofBioguideID: "P000613") == .sponsor)
        #expect(sponsorship.role(ofBioguideID: "B001278") == .cosponsor)
        #expect(sponsorship.role(ofBioguideID: "W000001") == nil)   // withdrew
        #expect(sponsorship.role(ofBioguideID: "Z999999") == nil)
    }

    @Test func linksAndDatesAreParsed() throws {
        let sponsorship = try makeSponsorship()
        #expect(sponsorship.congressGovURL?.absoluteString == "https://www.congress.gov/bill/119th-congress/house-bill/5334")
        // The newer of the two estimates.
        #expect(sponsorship.costEstimateURL?.absoluteString == "https://www.cbo.gov/publication/62382")
        let introduced = try #require(sponsorship.introducedDate)
        let shown = Calendar.current.dateComponents([.year, .month, .day], from: introduced)
        #expect(shown.year == 2025 && shown.month == 9 && shown.day == 11)
    }

    @Test func sparsePayloadStillBuilds() throws {
        let detail = try JSONDecoder().decode(BillSponsorshipDetailResponse.self, from: Data(#"{"bill":{}}"#.utf8))
        let sponsorship = BillSponsorship.make(detail: detail.bill, cosponsors: [])
        #expect(sponsorship.sponsors.isEmpty && sponsorship.cosponsors.isEmpty)
        #expect(sponsorship.cosponsorCount == 0)
        #expect(sponsorship.congressGovURL == nil && sponsorship.costEstimateURL == nil)
        #expect(!sponsorship.isBipartisan)
    }
}
