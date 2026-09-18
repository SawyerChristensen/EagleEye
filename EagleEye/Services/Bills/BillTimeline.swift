//
//  BillTimeline.swift
//  EagleEye
//
//  A bill's legislative history, built from Congress.gov's actions feed — the
//  same endpoint `CongressService.billVote` already reads for roll calls.
//
//  That feed reports most events twice: once as the chamber's own procedural
//  entry ("On motion to suspend the rules and pass the bill, as amended Agreed
//  to by voice vote.") and once as the Library of Congress's one-line summary
//  of it ("Passed/agreed to in House: …"). The LoC entries make a clean
//  milestone timeline; everything else is kept as the full procedural record
//  behind an expand button.
//

import Foundation

struct BillAction: Identifiable, Hashable, Codable {
    /// What stage of the process an action belongs to, for its icon.
    enum Kind: String, Codable {
        case introduced
        case committee
        case calendar
        case floor
        case resolvingDifferences
        case president
        case becameLaw
        case veto
        case other

        init(type: String?) {
            switch type {
            case "IntroReferral": self = .introduced
            case "Committee", "Discharge": self = .committee
            case "Calendars": self = .calendar
            case "Floor": self = .floor
            case "ResolvingDifferences", "NotUsed": self = .resolvingDifferences
            case "President": self = .president
            case "BecameLaw": self = .becameLaw
            case "Veto": self = .veto
            default: self = .other
            }
        }

        var symbolName: String {
            switch self {
            case .introduced: "doc.badge.plus"
            case .committee: "person.3"
            case .calendar: "calendar"
            case .floor: "building.columns"
            case .resolvingDifferences: "arrow.left.arrow.right"
            case .president: "person.fill"
            case .becameLaw: "scroll"
            case .veto: "xmark.seal"
            case .other: "circle"
            }
        }
    }

    let date: Date
    let text: String
    let kind: Kind
    /// True for the Library of Congress's summary entries.
    let isMilestone: Bool

    var id: String { "\(date.timeIntervalSince1970)|\(isMilestone)|\(text)" }
}

struct BillTimeline: Hashable, Codable {
    /// The Library of Congress's summary entries, newest first.
    let milestones: [BillAction]
    /// Every distinct action, newest first (milestones included).
    let allActions: [BillAction]

    var isEmpty: Bool { allActions.isEmpty }

    /// What the collapsed section shows: the milestones, or — for the rare bill
    /// the LoC hasn't summarized yet — the raw record.
    var headline: [BillAction] { milestones.isEmpty ? allActions : milestones }

    static let libraryOfCongress = "Library of Congress"

    /// Builds the timeline from the wire actions, which arrive newest first.
    /// Undated or blank entries are dropped, exact repeats collapse to one, and
    /// the feed's own order is kept within a day (a stable sort), since several
    /// floor steps share a date and only the feed knows their sequence.
    static func make(from actions: [BillActionsResponse.Action]) -> BillTimeline {
        var seen = Set<String>()
        let mapped: [(offset: Int, action: BillAction)] = actions.enumerated().compactMap { index, wire in
            guard let date = dateFormatter.date(from: wire.actionDate ?? ""),
                  let text = wire.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
            else { return nil }
            let isMilestone = wire.sourceSystem?.name == libraryOfCongress
            guard seen.insert("\(wire.actionDate ?? "")|\(isMilestone)|\(text)").inserted else { return nil }
            return (index, BillAction(date: date, text: text, kind: .init(type: wire.type), isMilestone: isMilestone))
        }
        let ordered = mapped
            .sorted { $0.action.date != $1.action.date ? $0.action.date > $1.action.date : $0.offset < $1.offset }
            .map(\.action)
        return BillTimeline(milestones: ordered.filter(\.isMilestone), allActions: ordered)
    }

    /// Congress.gov's "yyyy-MM-dd", read as a calendar day in the device's zone
    /// so it displays as the same day it names.
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

extension CongressService {
    /// The bill's full action history, or `nil` when it couldn't be loaded.
    func billTimeline(congress: Int, type: String, number: String) async -> BillTimeline? {
        guard let response = try? await getJSON(
            BillActionsResponse.self,
            path: "bill/\(congress)/\(type.lowercased())/\(number)/actions",
            queryItems: [URLQueryItem(name: "limit", value: "250")]
        ) else { return nil }
        return BillTimeline.make(from: response.actions)
    }
}
