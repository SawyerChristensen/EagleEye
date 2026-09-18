//
//  CongressCalendarLive.swift
//  EagleEye
//
//  Keeps the recess calendar current without an app update. Two official
//  sources are refreshed at most once a day and cached on-device:
//
//    • Senate — https://www.senate.gov/legislative/<year>_schedule.xml, the
//      machine-readable form of its tentative schedule. Stable URL pattern
//      (2025 and 2026 both resolve; a year not yet published redirects to HTML
//      and is ignored). When present for a year, it *replaces* the curated
//      list in `CongressCalendarDirectory`, so mid-year revisions are picked up.
//
//    • House — https://www.house.gov/legislative-activity, an HTML calendar
//      whose day cells are classed "district-work" / "holiday" / "in-session".
//      It only serves the months around today and is scraped, so it is used
//      only as a *fallback* for dates the curated Majority Leader calendar
//      doesn't cover. If the markup changes, parsing yields nothing and the
//      House simply reads `.unknown` again — the card never guesses.
//

import Foundation

struct CongressCalendarLive: Codable, Equatable {
    /// The Senate's non-legislative periods, by year.
    var senateRecessesByYear: [Int: [CongressCalendarDirectory.Recess]] = [:]
    /// Weekdays house.gov marks as district work or a federal holiday.
    var houseAwayDays: Set<CongressCalendarDirectory.CalendarDay> = []
    /// The span of days the house.gov page covered when it was read.
    var houseCoveredFrom: CongressCalendarDirectory.CalendarDay?
    var houseCoveredThrough: CongressCalendarDirectory.CalendarDay?
}

// MARK: - Parsers

enum SenateScheduleXML {
    /// The year and periods in a `<schedule>` document; `nil` for anything
    /// else (e.g. the HTML a not-yet-published year redirects to).
    static func parse(_ data: Data) -> (year: Int, recesses: [CongressCalendarDirectory.Recess])? {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), delegate.sawRoot, let year = delegate.year, !delegate.recesses.isEmpty else { return nil }
        return (year, delegate.recesses.sorted { $0.start < $1.start })
    }

    static func day(from text: String) -> CongressCalendarDirectory.CalendarDay? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        return .init(parts[0], parts[1], parts[2])
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var sawRoot = false
        var year: Int?
        var recesses: [CongressCalendarDirectory.Recess] = []
        private var text = ""
        private var begin: CongressCalendarDirectory.CalendarDay?
        private var end: CongressCalendarDirectory.CalendarDay?
        private var insideDate = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            text = ""
            if name == "schedule" { sawRoot = true }
            if name == "date" { insideDate = true; begin = nil; end = nil }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name {
            case "year" where !insideDate: year = Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
            case "beginDate": begin = SenateScheduleXML.day(from: text)
            case "endDate": end = SenateScheduleXML.day(from: text)
            case "date":
                insideDate = false
                // A one-day entry may omit its end date.
                if let begin {
                    let last = end ?? begin
                    if begin <= last { recesses.append(.init(start: begin, end: last)) }
                }
            default: break
            }
        }
    }
}

enum HouseCalendarHTML {
    /// The day cells of house.gov's legislative-activity calendar:
    /// `<td class="district-work">…<span class="screen-reader-text">October 5, 2026</span>`.
    static func parse(_ html: String) -> (away: Set<CongressCalendarDirectory.CalendarDay>, from: CongressCalendarDirectory.CalendarDay, through: CongressCalendarDirectory.CalendarDay)? {
        let pattern = #"<td class="([^"]*)">(?:\s*<a [^>]*>)?\s*<span aria-hidden="true">\d+</span>\s*<span class="screen-reader-text">([A-Za-z]+ \d{1,2}, \d{4})</span>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = CongressCalendarDirectory.easternCalendar
        formatter.timeZone = CongressCalendarDirectory.easternCalendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM d, yyyy"

        var away = Set<CongressCalendarDirectory.CalendarDay>()
        var all: [CongressCalendarDirectory.CalendarDay] = []
        let range = NSRange(html.startIndex..., in: html)
        for match in regex.matches(in: html, range: range) {
            guard let classRange = Range(match.range(at: 1), in: html),
                  let dateRange = Range(match.range(at: 2), in: html),
                  let date = formatter.date(from: String(html[dateRange])) else { continue }
            let day = CongressCalendarDirectory.CalendarDay(date: date.addingTimeInterval(12 * 3_600))
            all.append(day)
            let classes = html[classRange]
            if classes.contains("district-work") || classes.contains("holiday") { away.insert(day) }
        }
        // A page that parsed to only a handful of days isn't the calendar.
        guard all.count >= 28, let first = all.min(), let last = all.max() else { return nil }
        return (away, first, last)
    }
}

// MARK: - Store

enum CongressCalendarLiveStore {
    private static let storageKey = "congressCalendar.live.v1"
    private static let refreshedAtKey = "congressCalendar.live.refreshedAt"
    static let refreshInterval: TimeInterval = 24 * 60 * 60

    /// The decoded overlay, kept after its first read: `cached()` is a default
    /// argument on hot paths (view inits, status lookups), and decoding JSON on
    /// each was wasteful. Only used for `.standard`; tests pass their own suite.
    private static let memo = Memo()

    private final class Memo: @unchecked Sendable {
        private let lock = NSLock()
        private var value: CongressCalendarLive?
        private var isLoaded = false

        func get(_ load: () -> CongressCalendarLive?) -> CongressCalendarLive? {
            lock.lock(); defer { lock.unlock() }
            if !isLoaded { value = load(); isLoaded = true }
            return value
        }

        func set(_ newValue: CongressCalendarLive?) {
            lock.lock(); defer { lock.unlock() }
            value = newValue; isLoaded = true
        }
    }

    static func cached(in defaults: UserDefaults = .standard) -> CongressCalendarLive? {
        let load: () -> CongressCalendarLive? = {
            defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(CongressCalendarLive.self, from: $0) }
        }
        return defaults === UserDefaults.standard ? memo.get(load) : load()
    }

    /// Refreshes both sources if the cache is older than a day, and returns
    /// whatever is current. Each source is independent: one failing leaves the
    /// other (and any previously cached copy of the failed one) intact.
    static func refreshIfNeeded(
        now: Date = Date(),
        session: URLSession = NetworkingSession.shared,
        defaults: UserDefaults = .standard
    ) async -> CongressCalendarLive? {
        var live = cached(in: defaults) ?? CongressCalendarLive()
        let last = defaults.double(forKey: refreshedAtKey)
        guard last == 0 || now.timeIntervalSince1970 - last >= refreshInterval else { return live }

        let today = CongressCalendarDirectory.CalendarDay(date: now)
        // In December next year's schedule is usually out; pick it up early.
        let years = today.month == 12 ? [today.year, today.year + 1] : [today.year]
        for year in years {
            guard let url = URL(string: "https://www.senate.gov/legislative/\(year)_schedule.xml"),
                  let (data, _) = try? await session.data(from: url),
                  let parsed = SenateScheduleXML.parse(data), parsed.year == year else { continue }
            live.senateRecessesByYear[year] = parsed.recesses
        }

        if let url = URL(string: "https://www.house.gov/legislative-activity"),
           let (data, _) = try? await session.data(from: url),
           let html = String(data: data, encoding: .utf8),
           let parsed = HouseCalendarHTML.parse(html) {
            live.houseAwayDays = parsed.away
            live.houseCoveredFrom = parsed.from
            live.houseCoveredThrough = parsed.through
        }

        if let data = try? JSONEncoder().encode(live) {
            defaults.set(data, forKey: storageKey)
            defaults.set(now.timeIntervalSince1970, forKey: refreshedAtKey)
            if defaults === UserDefaults.standard { memo.set(live) }
        }
        return live
    }
}
