//
//  SampleData.swift
//  EagleEye
//
//  Placeholder data so the UI has something to show before a real
//  Congress data source (e.g. the Congress.gov API) is wired up.
//
//  Every name, bill, description, committee, and funder below is a generic
//  "Sample ..." placeholder rather than something that reads like real
//  content — on purpose, so this data can never be mistaken for a live API
//  response on screen. Structural fields (dates, party, chamber, status,
//  state, district, coordinates) stay realistic since the UI depends on
//  them to render correctly; only free-text identity fields are genericized.
//

import Foundation

// Placeholder data is compiled into DEBUG builds only, so it never bloats the
// shipping app. Production code paths that used to fall back to this must be
// guarded with `#if DEBUG` (see BillsStore / RepresentativesStore).
#if DEBUG
enum SampleData {
    /// A few placeholder bills for the home feed.
    static let bills: [Bill] = {
        let now = Date()
        func daysAgo(_ days: Int) -> Date {
            Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now
        }

        return [
            Bill(
                title: "H.R. 1842 — Sample Bill",
                summary: "Sample description of what this bill would do.",
                chamber: .house,
                status: .passedHouse,
                latestActionDate: daysAgo(1),
                topics: ["Sample Topic"]
            ),
            Bill(
                title: "S. 920 — Sample Bill",
                summary: "Sample description of what this bill would do.",
                chamber: .senate,
                status: .inCommittee,
                latestActionDate: daysAgo(2),
                topics: ["Sample Topic"]
            ),
            Bill(
                title: "H.R. 305 — Sample Bill",
                summary: "Sample description of what this bill would do.",
                chamber: .house,
                status: .introduced,
                latestActionDate: daysAgo(3),
                topics: ["Sample Topic"]
            ),
            Bill(
                title: "H.R. 448 — Sample Bill",
                summary: "Sample description of what this bill would do.",
                chamber: .house,
                status: .passedHouse,
                latestActionDate: daysAgo(4),
                topics: ["Sample Topic"],
                failedChamber: .senate
            ),
            Bill(
                title: "S. 1156 — Sample Bill",
                summary: "Sample description of what this bill would do.",
                chamber: .senate,
                status: .passedSenate,
                latestActionDate: daysAgo(5),
                topics: ["Sample Topic"]
            ),
            Bill(
                title: "H.R. 77 — Sample Bill",
                summary: "Sample description of what this bill would do.",
                chamber: .house,
                status: .toPresident,
                latestActionDate: daysAgo(6),
                topics: ["Sample Topic"]
            ),
            Bill(
                title: "S. 64 — Sample Bill",
                summary: "Sample description of what this bill would do.",
                chamber: .senate,
                status: .enacted,
                latestActionDate: daysAgo(9),
                topics: ["Sample Topic"]
            ),
        ]
    }()

    /// The user's current congressional delegation (placeholder).
    static let representatives: [Representative] = {
        let now = Date()
        func yearsAgo(_ years: Int) -> Date {
            Calendar.current.date(byAdding: .year, value: -years, to: now) ?? now
        }
        func daysAgo(_ days: Int) -> Date {
            Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now
        }

        return [
            Representative(
                name: "Sample Name 1",
                party: .democrat,
                office: .senator,
                state: "California",
                officeLatitude: 37.7749,
                officeLongitude: -122.4194,
                tenureStart: yearsAgo(11),
                committees: ["Sample Committee 1", "Sample Committee 2", "Sample Committee 3"],
                keyVotes: [
                    VoteRecord(billTitle: "H.R. 1842 — Sample Bill", position: .yea, date: daysAgo(1)),
                    VoteRecord(billTitle: "S. 1156 — Sample Bill", position: .yea, date: daysAgo(5)),
                    VoteRecord(billTitle: "H.R. 305 — Sample Bill", position: .nay, date: daysAgo(3)),
                ],
                sponsoredBills: [
                    LegislationRef(title: "S. 1156 — Sample Bill"),
                    LegislationRef(title: "S. 64 — Sample Bill"),
                ],
                cosponsoredBills: [
                    LegislationRef(title: "H.R. 1842 — Sample Bill"),
                    LegislationRef(title: "S. 920 — Sample Bill"),
                ],
                funders: [
                    Funder(name: "Sample PAC 1", amount: 412_000, category: "Sample Category"),
                    Funder(name: "Sample PAC 2", amount: 305_500, category: "Sample Category"),
                    Funder(name: "Sample PAC 3", amount: 188_200, category: "Sample Category"),
                ],
                individualFunders: [
                    Funder(name: "Sample Individual Funder 1", amount: 128_400, category: "Sample Category"),
                    Funder(name: "Sample Individual Funder 2", amount: 74_900, category: "Sample Category"),
                    Funder(name: "Sample Individual Funder 3", amount: 61_250, category: "Sample Category"),
                ]
            ),
            Representative(
                name: "Sample Name 2",
                party: .republican,
                office: .senator,
                state: "California",
                officeLatitude: 34.0522,
                officeLongitude: -118.2437,
                tenureStart: yearsAgo(5),
                committees: ["Sample Committee 1", "Sample Committee 2", "Sample Committee 3"],
                keyVotes: [
                    VoteRecord(billTitle: "H.R. 305 — Sample Bill", position: .yea, date: daysAgo(3)),
                    VoteRecord(billTitle: "S. 1156 — Sample Bill", position: .nay, date: daysAgo(5)),
                    VoteRecord(billTitle: "S. 64 — Sample Bill", position: .yea, date: daysAgo(9)),
                ],
                sponsoredBills: [
                    LegislationRef(title: "H.R. 305 — Sample Bill"),
                ],
                cosponsoredBills: [
                    LegislationRef(title: "S. 64 — Sample Bill"),
                ],
                funders: [
                    Funder(name: "Sample PAC 1", amount: 521_000, category: "Sample Category"),
                    Funder(name: "Sample PAC 2", amount: 398_750, category: "Sample Category"),
                    Funder(name: "Sample PAC 3", amount: 142_900, category: "Sample Category"),
                ]
            ),
            Representative(
                name: "Sample Name 3",
                party: .independent,
                office: .representative,
                state: "California",
                district: 12,
                officeLatitude: 37.8044,
                officeLongitude: -122.2712,
                tenureStart: yearsAgo(3),
                committees: ["Sample Committee 1", "Sample Committee 2"],
                keyVotes: [
                    VoteRecord(billTitle: "H.R. 77 — Sample Bill", position: .yea, date: daysAgo(6)),
                    VoteRecord(billTitle: "H.R. 1842 — Sample Bill", position: .yea, date: daysAgo(1)),
                    VoteRecord(billTitle: "H.R. 305 — Sample Bill", position: .notVoting, date: daysAgo(3)),
                ],
                sponsoredBills: [
                    LegislationRef(title: "H.R. 77 — Sample Bill"),
                ],
                cosponsoredBills: [
                    LegislationRef(title: "H.R. 1842 — Sample Bill"),
                    LegislationRef(title: "S. 64 — Sample Bill"),
                ],
                funders: [
                    Funder(name: "Sample PAC 1", amount: 96_400, category: "Sample Category"),
                    Funder(name: "Sample PAC 2", amount: 84_100, category: "Sample Category"),
                    Funder(name: "Sample PAC 3", amount: 51_300, category: "Sample Category"),
                ]
            ),
        ]
    }()

    /// The user's state governor (placeholder), matching the sample
    /// delegation's state so `RepresentativesView` previews show both
    /// sections at once.
    static let governor = Governor(
        name: "Sample Name",
        party: .democrat,
        state: "CA"
    )
}
#endif
