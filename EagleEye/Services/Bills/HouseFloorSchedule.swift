//
//  HouseFloorSchedule.swift
//  EagleEye
//
//  What the House plans to take up on the floor this week, from the Clerk's
//  "Bills to be Considered on the House Floor" feed (docs.house.gov/floor) — a
//  public-domain XML file published per week, keyed by that week's Monday. It's
//  the one place the app can show legislation *before* the vote, which is when
//  taking a stance and calling a representative can still matter.
//
//  The Senate publishes no equivalent, so this is House-only, and weeks the
//  House is away simply have no file.
//

import Foundation

/// One measure on the week's floor schedule.
struct HouseFloorItem: Identifiable, Hashable {
    let id: String
    /// The measure as the Clerk labels it, e.g. "H.R. 309" or
    /// "Senate amendments to H.R. 5334".
    let label: String
    /// The Clerk's title for it, e.g. "PROOF Act, as amended".
    let title: String
    /// Link to the text being considered, when the feed provides one.
    let textURL: URL?
    /// The measure's identifiers, when `label` names one the app can open.
    let reference: LegislationRef?
}

/// The week's items under one of the Clerk's headings (suspension of the
/// rules, pursuant to a rule, …), in the feed's order.
struct HouseFloorCategory: Identifiable, Hashable {
    let name: String
    let items: [HouseFloorItem]
    var id: String { name }
}

struct HouseFloorSchedule: Hashable {
    /// The Monday the schedule is filed under.
    let weekOf: Date
    let lastUpdated: Date?
    let categories: [HouseFloorCategory]

    var itemCount: Int { categories.reduce(0) { $0 + $1.items.count } }
    var isEmpty: Bool { itemCount == 0 }
}

// MARK: - Measure labels

enum HouseFloorMeasure {
    /// Clerk prefixes → Congress.gov type codes. Longest first, so "H.J. Res."
    /// isn't read as "H." and "S." doesn't swallow "S.J. Res.".
    private static let prefixes: [(pattern: String, type: String)] = [
        (#"H\.\s*Con\.\s*Res\."#, "HCONRES"),
        (#"S\.\s*Con\.\s*Res\."#, "SCONRES"),
        (#"H\.\s*J\.\s*Res\."#, "HJRES"),
        (#"S\.\s*J\.\s*Res\."#, "SJRES"),
        (#"H\.\s*Res\."#, "HRES"),
        (#"S\.\s*Res\."#, "SRES"),
        (#"H\.\s*R\."#, "HR"),
        (#"S\."#, "S"),
    ]

    /// The measure named in a Clerk label. Finds it anywhere in the string, so
    /// "Senate amendments to H.R. 5334" resolves to H.R. 5334.
    static func parse(_ label: String) -> (type: String, number: String)? {
        for prefix in prefixes {
            let pattern = #"(?<![A-Za-z.])"# + prefix.pattern + #"\s*(\d+)"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)),
                  let numberRange = Range(match.range(at: 1), in: label) else { continue }
            return (prefix.type, String(label[numberRange]))
        }
        return nil
    }
}

// MARK: - Parsing

/// Reads the Clerk's `<floorschedule>` XML.
final class HouseFloorScheduleParser: NSObject, XMLParserDelegate {
    private var congress: Int?
    private var weekOf: Date?
    private var lastUpdated: Date?
    private var categories: [HouseFloorCategory] = []
    private var sawRoot = false

    private var categoryName: String?
    private var categoryItems: [HouseFloorItem] = []

    private var itemID: String?
    private var itemRemoved = false
    private var itemLabel = ""
    private var itemTitle = ""
    private var itemURL: URL?
    private var text = ""

    /// `nil` when the data isn't a floor schedule — notably the HTML page the
    /// server returns (with HTTP 200) for a week that has no schedule.
    static func parse(_ data: Data) -> HouseFloorSchedule? {
        let delegate = HouseFloorScheduleParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), delegate.sawRoot, let weekOf = delegate.weekOf else { return nil }
        return HouseFloorSchedule(weekOf: weekOf, lastUpdated: delegate.lastUpdated, categories: delegate.categories)
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        text = ""
        switch name {
        case "floorschedule":
            sawRoot = true
            congress = attributes["congress-num"].flatMap(Int.init)
            // Anchored to noon Eastern, not midnight: formatted on a device
            // further west, midnight Eastern is still the previous evening and
            // the schedule read "Week of September 13" for the week of the 14th.
            weekOf = attributes["week-date"]
                .flatMap(Self.dayFormatter.date(from:))?
                .addingTimeInterval(12 * 3_600)
            lastUpdated = attributes["update-date"].flatMap(Self.timestamp(from:))
        case "category":
            categoryName = attributes["type"]
            categoryItems = []
        case "floor-item":
            itemID = attributes["id"]
            // An item pulled from the schedule keeps its entry with a remove-date.
            itemRemoved = !(attributes["remove-date"] ?? "").isEmpty
            itemLabel = ""; itemTitle = ""; itemURL = nil
        case "file":
            if itemURL == nil, let raw = attributes["doc-url"] {
                // The feed still writes http:// links; the host serves https.
                itemURL = URL(string: raw.replacingOccurrences(of: "http://", with: "https://"))
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch name {
        case "legis-num":
            itemLabel = Self.collapsed(text)
        case "floor-text":
            itemTitle = Self.collapsed(text)
        case "floor-item":
            defer { itemID = nil }
            guard !itemRemoved, !itemLabel.isEmpty || !itemTitle.isEmpty else { return }
            let measure = HouseFloorMeasure.parse(itemLabel)
            let reference = measure.map {
                LegislationRef(congress: congress, type: $0.type, number: $0.number, title: itemTitle.isEmpty ? itemLabel : itemTitle)
            }
            categoryItems.append(HouseFloorItem(
                id: itemID ?? "\(itemLabel)|\(itemTitle)",
                label: itemLabel,
                title: itemTitle,
                textURL: itemURL,
                reference: reference
            ))
        case "category":
            if let categoryName, !categoryItems.isEmpty {
                categories.append(HouseFloorCategory(name: categoryName, items: categoryItems))
            }
            categoryName = nil
        default:
            break
        }
    }

    /// The feed hard-wraps titles mid-phrase ("Illegal Red Snapper \nand Tuna…").
    private static func collapsed(_ raw: String) -> String {
        raw.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// "2026-09-15T11:20:08.180" — Eastern wall-clock, no zone designator.
    private static func timestamp(from raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: String(raw.prefix(19)))
    }
}

// MARK: - Service

struct HouseFloorService {
    var session: URLSession = NetworkingSession.shared

    /// The Monday (Eastern time) of the week containing `date`.
    static func monday(ofWeekContaining date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        calendar.firstWeekday = 2
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return start
    }

    static func url(forWeekOf monday: Date) -> URL? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyyMMdd"
        let stamp = formatter.string(from: monday)
        return URL(string: "https://docs.house.gov/floor/Download.aspx?file=/billsthisweek/\(stamp)/\(stamp).xml")
    }

    /// The schedule for the week containing `date`, or `nil` when the House
    /// has published none for it (a recess week) or the request fails.
    func schedule(forWeekContaining date: Date = Date()) async -> HouseFloorSchedule? {
        guard let url = Self.url(forWeekOf: Self.monday(ofWeekContaining: date)),
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode,
              let schedule = HouseFloorScheduleParser.parse(data), !schedule.isEmpty
        else { return nil }
        return schedule
    }
}
