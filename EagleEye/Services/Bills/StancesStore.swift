//
//  StancesStore.swift
//  EagleEye
//
//  Remembers where the user stands on each bill — support or oppose — so the
//  app can score how often each of their representatives votes the way they
//  would have (see `AlignmentCalculator`). Entirely on-device and
//  UserDefaults-backed, like `BookmarksStore`; a stance never leaves the phone.
//

import Foundation
import Observation

/// The user's own position on a bill.
enum BillStance: String, Codable, CaseIterable {
    case support
    case oppose

    /// The stance's display name. Keyed explicitly rather than by its English
    /// text because "Support" already exists in the catalog as the Settings
    /// screen's customer-support header, which translates differently.
    var localizedName: String {
        switch self {
        case .support:
            String(localized: "stance.support", defaultValue: "Support", comment: "The user's stance on a bill: they are in favor of it. A verb/label on a button, not customer support.")
        case .oppose:
            String(localized: "stance.oppose", defaultValue: "Oppose", comment: "The user's stance on a bill: they are against it.")
        }
    }

    /// The floor vote that matches this stance: supporting a bill agrees with
    /// a "Yea" on its passage, opposing it agrees with a "Nay".
    var matchingPosition: VotePosition {
        switch self {
        case .support: .yea
        case .oppose: .nay
        }
    }
}

/// One recorded stance, carrying enough of the bill to list it and reopen it
/// later without the home feed still holding that bill.
struct StanceRecord: Codable, Hashable, Identifiable {
    /// `Bill.stableKey`, e.g. "119-HR-1842".
    let billKey: String
    var stance: BillStance
    /// The bill's display name at the time the stance was taken.
    let billTitle: String
    let congress: Int
    let billType: String
    let billNumber: String
    /// When the stance was last set or changed.
    var date: Date

    var id: String { billKey }

    /// A navigable reference so a stance row can open the bill's detail screen.
    var legislationRef: LegislationRef {
        LegislationRef(congress: congress, type: billType, number: billNumber, title: billTitle)
    }
}

@MainActor
@Observable
final class StancesStore {
    /// Every stance the user has taken, keyed by `Bill.stableKey`.
    private(set) var records: [String: StanceRecord] = [:]

    private let defaults: UserDefaults
    private static let storageKey = "billStances.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([String: StanceRecord].self, from: data) {
            records = decoded
        }
    }

    /// Stances newest first, for the "Your Stances" list.
    var sortedRecords: [StanceRecord] {
        records.values.sorted { $0.date > $1.date }
    }

    func stance(for bill: Bill) -> BillStance? {
        guard let key = bill.stableKey else { return nil }
        return records[key]?.stance
    }

    func stance(forKey key: String) -> BillStance? {
        records[key]?.stance
    }

    /// Sets the user's stance on a bill; passing the stance they already hold
    /// clears it, so each button doubles as its own "undo".
    func toggle(_ stance: BillStance, for bill: Bill) {
        guard let key = bill.stableKey,
              let congress = bill.congress,
              let billType = bill.billType,
              let billNumber = bill.billNumber else { return }
        if records[key]?.stance == stance {
            records.removeValue(forKey: key)
        } else {
            records[key] = StanceRecord(
                billKey: key,
                stance: stance,
                billTitle: bill.displayName,
                congress: congress,
                billType: billType,
                billNumber: billNumber,
                date: Date()
            )
        }
        save()
    }

    func remove(_ record: StanceRecord) {
        records.removeValue(forKey: record.billKey)
        save()
    }

    func removeAll() {
        records.removeAll()
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
