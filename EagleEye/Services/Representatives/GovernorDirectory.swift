//
//  GovernorDirectory.swift
//  EagleEye
//
//  Every current U.S. state governor, retrieved the same way
//  `NationalHouseDirectory` retrieves every House member — but there's no
//  free federal API for state executives, since Congress.gov and OpenFEC both
//  stop at the legislative and campaign-finance data they're built for. So,
//  like `MarketPerformanceService`'s year-end snapshot, this is a
//  hand-curated list rather than a live fetch — one that changes only after
//  an election or a resignation/succession, not a data feed worth polling.
//
//  Portrait URLs point at the official headshots published on the National
//  Governors Association's governors directory (nga.org/governors) — the
//  same source used for the "Photos" NGA maintains per sitting governor.
//
//  The map (state-zoom governor pins + party-tinted state outlines) and
//  `RepresentativesStore` both resolve entries from this table. Updating after
//  an election: add each winner to `incoming` with the day they're sworn in,
//  and the app hands over by itself on that day. Once they're in office, move
//  them into `seated` with their NGA portrait.
//
//  Last audited 2026-12-20. `seated` matches the NGA's current-governors page
//  for all 50 states. `incoming` is every governor-elect from November 2026
//  who isn't the incumbent: winners from MultiState's certified results and
//  Wikipedia, swearing-in dates from each one's Wikipedia entry checked against
//  the day their state's constitution sets. Two needed settling: Georgia is
//  Jan 12 (the inauguration its governor-elect announced) and Oklahoma Jan 11
//  (the second Monday, as the constitution and the state's announced schedule have it;
//  Wikipedia's Jan 14 is an error).
//

import Foundation

enum GovernorDirectory {
    /// When the roster below was last audited end-to-end against the NGA
    /// governors directory and Wikipedia's "List of current United States
    /// governors" (see the file header). `CuratedDirectoryFreshnessTests`
    /// fails once this is more than six months stale, forcing a re-audit.
    static let lastVerified = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20)) ?? .distantPast

    /// Who was in office at the last audit. Read through `governors(on:)`, which
    /// applies the handovers since.
    static let seated: [Governor] = [
        Governor(name: "Kay Ivey", party: .republican, state: "AL", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2018/01/Governor-Ivey-2019-Headshot-scaled.jpg")),
        Governor(name: "Jonathan Kreiss-Tomkins", party: .democrat, state: "AK", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2026/12/Jonathan-Kreiss-Tomkins-in-Sitka2.jpg"), tookOffice: noon(2026, 12, 7)),
        Governor(name: "Katie Hobbs", party: .democrat, state: "AZ", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/governor-katie-hobbs-scaled.jpeg")),
        Governor(name: "Sarah Huckabee Sanders", party: .republican, state: "AR", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/Governor-Headshot-sanders-e1756131825437.jpg")),
        Governor(name: "Gavin Newsom", party: .democrat, state: "CA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/1200px-Gavin_Newsom_official_photo_square.jpg")),
        Governor(name: "Jared Polis", party: .democrat, state: "CO", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/01/Colorado-Jared-Polis-November-2019.jpg")),
        Governor(name: "Ned Lamont", party: .democrat, state: "CT", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/govlamont-scaled.jpg")),
        Governor(name: "Matt Meyer", party: .democrat, state: "DE", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/matt-meyer_800x600.jpg")),
        Governor(name: "Ron DeSantis", party: .republican, state: "FL", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/Ron_DeSantis_Official_Portrait_113th_Congress.jpg")),
        Governor(name: "Brian Kemp", party: .republican, state: "GA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/GovBrianKemp_2024WEB.jpg")),
        Governor(name: "Josh Green", party: .democrat, state: "HI", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2022/12/Governor_Josh_Green.jpg")),
        Governor(name: "Brad Little", party: .republican, state: "ID", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/governor_little_square.jpg")),
        Governor(name: "JB Pritzker", party: .democrat, state: "IL", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/2026-JB-Headshot.jpg")),
        Governor(name: "Mike Braun", party: .republican, state: "IN", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/GMB-Official-Headshot-scaled.jpg")),
        Governor(name: "Kim Reynolds", party: .republican, state: "IA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/Governor-Reynolds-2025-Headshot_square.jpg")),
        Governor(name: "Laura Kelly", party: .democrat, state: "KS", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/kelly_square.jpg")),
        Governor(name: "Andy Beshear", party: .democrat, state: "KY", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/12/Governor-Beshear_Official-Picture_square-scaled.jpg")),
        Governor(name: "Jeff Landry", party: .republican, state: "LA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2024/01/Governor-Landry-Official-Portrait_square-scaled.jpg")),
        Governor(name: "Janet Mills", party: .democrat, state: "ME", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/3218_Gov-Janet-Mills-20230307_square-scaled.jpg")),
        Governor(name: "Wes Moore", party: .democrat, state: "MD", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/governor-wes-moore-official-portrait_square.jpg")),
        Governor(name: "Maura Healey", party: .democrat, state: "MA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/Maura_Healey_square.jpg")),
        Governor(name: "Gretchen Whitmer", party: .democrat, state: "MI", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/GovWhitmerPortMaster_square-scaled.jpg")),
        Governor(name: "Tim Walz", party: .democrat, state: "MN", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/Governor-Walz-2024_square.jpg")),
        Governor(name: "Tate Reeves", party: .republican, state: "MS", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2020/01/headshot-governor-tate-reeves_R_square.jpg")),
        Governor(name: "Mike Kehoe", party: .republican, state: "MO", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/Governor-Mike-Kehoe_square-scaled.jpg")),
        Governor(name: "Greg Gianforte", party: .republican, state: "MT", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2020/11/Montana-Greg-Gianforte-January-2021.jpg")),
        Governor(name: "Jim Pillen", party: .republican, state: "NE", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/Governor_Pillen.png")),
        Governor(name: "Joe Lombardo", party: .republican, state: "NV", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/Governor-Joe-Lombardo_Official-Photo-scaled.jpg")),
        Governor(name: "Kelly Ayotte", party: .republican, state: "NH", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/ayotte_portrait-for-online.jpg")),
        Governor(name: "Mikie Sherrill", party: .democrat, state: "NJ", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2026/01/home-gov_official_square.jpg")),
        Governor(name: "Michelle Lujan Grisham", party: .democrat, state: "NM", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/02/New-Mexico-Michelle-Lujan-Grisham-January-2018.jpg")),
        Governor(name: "Kathy Hochul", party: .democrat, state: "NY", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2021/08/GovernorHochul.jpg")),
        Governor(name: "Josh Stein", party: .democrat, state: "NC", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/Josh-Stein_NC.jpg")),
        Governor(name: "Kelly Armstrong", party: .republican, state: "ND", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2024/12/GovernorArmstrong.jpg")),
        Governor(name: "Mike DeWine", party: .republican, state: "OH", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/01/Gov-Mike-DeWine.jpg")),
        Governor(name: "Kevin Stitt", party: .republican, state: "OK", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/06/Oklahoma-Kevin-Stitt-June-2019.jpg")),
        Governor(name: "Tina Kotek", party: .democrat, state: "OR", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/Governor-Tina-Kotek_Official.jpg")),
        Governor(name: "Josh Shapiro", party: .democrat, state: "PA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2023/01/JDS_headshot.png")),
        Governor(name: "Dan McKee", party: .democrat, state: "RI", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2021/03/Gov-Dan-Mckee-400.png")),
        Governor(name: "Henry McMaster", party: .republican, state: "SC", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/McMaster-Gov.-2025a-full-size_square-scaled.jpg")),
        Governor(name: "Larry Rhoden", party: .republican, state: "SD", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/Governor-Rhoden-square-scaled.jpg")),
        Governor(name: "Bill Lee", party: .republican, state: "TN", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/GBL_2022_square.jpg")),
        Governor(name: "Greg Abbott", party: .republican, state: "TX", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2018/07/TX_Gov_Greg_Abbott.png")),
        Governor(name: "Spencer Cox", party: .republican, state: "UT", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2021/01/Governor_Cox_official_square-scaled.jpg")),
        Governor(name: "Phil Scott", party: .republican, state: "VT", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/02/Vermont-Phil-Scott-November-2018.jpg")),
        Governor(name: "Abigail Spanberger", party: .democrat, state: "VA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2026/01/Abigail_Spanberger_2026.jpg")),
        Governor(name: "Bob Ferguson", party: .democrat, state: "WA", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/Bob_Ferguson.jpg")),
        Governor(name: "Patrick Morrisey", party: .republican, state: "WV", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2025/01/Patrick-Morrisey-scaled-1.jpg")),
        Governor(name: "Tony Evers", party: .democrat, state: "WI", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/09/Wisconsin-Tony-Evers-January-2019.jpg")),
        Governor(name: "Mark Gordon", party: .republican, state: "WY", portraitURL: URL(string: "https://www.nga.org/wp-content/uploads/2019/01/Wyoming-Mark-Gordon-November-2019.jpg")),
    ]

    /// Governors-elect who take over from someone in `seated`, in the order
    /// they're sworn in. No portraits: the NGA publishes one once a governor is
    /// in office, and until it's added here the app shows initials.
    static let incoming: [Governor] = [
        Governor(name: "Jocelyn Benson", party: .democrat, state: "MI", tookOffice: noon(2027, 1, 1)),
        Governor(name: "Deb Haaland", party: .democrat, state: "NM", tookOffice: noon(2027, 1, 1)),
        Governor(name: "Xavier Becerra", party: .democrat, state: "CA", tookOffice: noon(2027, 1, 4)),
        Governor(name: "Amy Klobuchar", party: .democrat, state: "MN", tookOffice: noon(2027, 1, 4)),
        Governor(name: "Aaron Ford", party: .democrat, state: "NV", tookOffice: noon(2027, 1, 4)),
        Governor(name: "David Crowley", party: .democrat, state: "WI", tookOffice: noon(2027, 1, 4)),
        Governor(name: "Eric Barlow", party: .republican, state: "WY", tookOffice: noon(2027, 1, 4)),
        Governor(name: "Byron Donalds", party: .republican, state: "FL", tookOffice: noon(2027, 1, 5)),
        Governor(name: "Helena Foulkes", party: .democrat, state: "RI", tookOffice: noon(2027, 1, 5)),
        Governor(name: "Hannah Pingree", party: .democrat, state: "ME", tookOffice: noon(2027, 1, 6)),
        Governor(name: "Cindy Holscher", party: .democrat, state: "KS", tookOffice: noon(2027, 1, 11)),
        Governor(name: "Amy Acton", party: .democrat, state: "OH", tookOffice: noon(2027, 1, 11)),
        Governor(name: "Mike Mazzei", party: .republican, state: "OK", tookOffice: noon(2027, 1, 11)),
        Governor(name: "Phil Weiser", party: .democrat, state: "CO", tookOffice: noon(2027, 1, 12)),
        Governor(name: "Keisha Lance Bottoms", party: .democrat, state: "GA", tookOffice: noon(2027, 1, 12)),
        Governor(name: "Rob Sand", party: .democrat, state: "IA", tookOffice: noon(2027, 1, 12)),
        Governor(name: "Alan Wilson", party: .republican, state: "SC", tookOffice: noon(2027, 1, 13)),
        Governor(name: "Marsha Blackburn", party: .republican, state: "TN", tookOffice: noon(2027, 1, 16)),
        Governor(name: "Tommy Tuberville", party: .republican, state: "AL", tookOffice: noon(2027, 1, 18)),
        Governor(name: "Gina Hinojosa", party: .democrat, state: "TX", tookOffice: noon(2027, 1, 19)),
    ]

    /// Every state's governor today.
    static var all: [Governor] { governors(on: Date()) }

    /// Every state's governor as of `date`, with each governor-elect in place
    /// from the day they're sworn in.
    static func governors(on date: Date) -> [Governor] {
        let arrived = incoming.filter { ($0.tookOffice ?? .distantFuture) <= date }
        return seated.map { governor in arrived.last { $0.state == governor.state } ?? governor }
    }

    /// The governor of the given state, matched by two-letter postal code.
    static func governor(forState state: String, on date: Date = Date()) -> Governor? {
        governors(on: date).first { $0.state.caseInsensitiveCompare(state) == .orderedSame }
    }

    /// Noon Eastern, around when most states swear a governor in.
    private static func noon(_ year: Int, _ month: Int, _ day: Int) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: 12)
        return CongressCalendarDirectory.easternCalendar.date(from: components) ?? .distantFuture
    }
}
