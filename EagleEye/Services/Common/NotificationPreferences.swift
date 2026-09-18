//
//  NotificationPreferences.swift
//  EagleEye
//
//  The user's per-category notification switches, shown in Settings. Each
//  notifier consults its category before posting, so switching one off is
//  immediate and doesn't touch the system-level permission. Everything
//  defaults to on: a category only exists because the user did something to
//  ask for it (bookmarked a bill, set up their delegation).
//

import Foundation

enum NotificationCategory: String, CaseIterable, Identifiable {
    /// A bookmarked bill changed status.
    case savedBills
    /// A bill in the feed was signed into law.
    case newLaws
    /// One of the user's members of Congress cast a new passage vote.
    case representativeVotes
    /// A bill in a policy area the user follows cleared a chamber or became law.
    case followedTopics
    /// The Sunday-evening summary of the week (see `WeeklyRecap`).
    case weeklyRecap

    var id: String { rawValue }

    var defaultsKey: String { "notifications.\(rawValue).enabled" }

    func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        // `object(forKey:)` distinguishes "never set" (on) from an explicit off.
        defaults.object(forKey: defaultsKey) as? Bool ?? true
    }

    func setEnabled(_ enabled: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: defaultsKey)
    }
}

// MARK: - Settings presentation

extension NotificationCategory {
    var settingsTitle: String {
        switch self {
        case .savedBills:
            String(localized: "Saved bill updates", comment: "Settings toggle: notify when a bookmarked bill changes status.")
        case .newLaws:
            String(localized: "New laws", comment: "Settings toggle: notify when a bill is signed into law.")
        case .representativeVotes:
            String(localized: "Votes by your representatives", comment: "Settings toggle: notify when one of the user's members of Congress casts a vote.")
        case .followedTopics:
            String(localized: "Topics you follow", comment: "Settings toggle: notify when a bill in a followed policy area advances.")
        case .weeklyRecap:
            String(localized: "Weekly recap", comment: "Settings toggle: a Sunday-evening notification summarizing the week in Congress.")
        }
    }

    var systemImage: String {
        switch self {
        case .savedBills: "bookmark"
        case .newLaws: "scroll"
        case .representativeVotes: "checklist"
        case .followedTopics: "star"
        case .weeklyRecap: "calendar"
        }
    }
}
