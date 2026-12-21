//
//  Governor.swift
//  EagleEye
//
//  A state's chief executive, tracked separately from `Representative` since
//  governors carry none of that model's congressional fields (chamber,
//  district, committees, sponsored bills, and so on).
//

import Foundation

/// A U.S. state governor.
struct Governor: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let party: Party
    /// Two-letter postal code, matching `MapBoundary.state`.
    let state: String
    /// Official headshot, sourced from the National Governors Association's
    /// governors directory (nga.org/governors). When `nil`, the UI falls
    /// back to initials, same as `Representative.portraitURL`.
    let portraitURL: URL?
    /// When they were sworn in, recorded for those who took over after a
    /// handover the app knows about, so a predecessor's laws aren't credited to
    /// them. `nil` when it isn't recorded.
    let tookOffice: Date?

    init(id: UUID = UUID(), name: String, party: Party, state: String, portraitURL: URL? = nil, tookOffice: Date? = nil) {
        self.id = id
        self.name = name
        self.party = party
        self.state = state
        self.portraitURL = portraitURL
        self.tookOffice = tookOffice
    }

    /// The state's full name, e.g. "California" for "CA".
    var stateName: String { MapBoundary.stateName(for: state) }

    /// The state's capital city, e.g. "Sacramento" for "CA".
    var capitalCity: String { MapBoundary.capitalCity(for: state) }

    /// e.g. "Governor of California, Democrat".
    var roleDescription: String { "Governor of \(stateName), \(party.rawValue)" }
}
