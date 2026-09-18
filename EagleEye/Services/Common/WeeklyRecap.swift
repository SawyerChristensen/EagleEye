//
//  WeeklyRecap.swift
//  EagleEye
//
//  A once-a-week local notification — Sunday evening — summing up the week: how
//  many bills cleared a chamber or became law, and how many votes the user's
//  own members cast. There's no server to send it, so the app keeps exactly one
//  pending notification and rewrites it with the freshest numbers every time it
//  refreshes (foreground or background). If the app never runs that week, the
//  last numbers it wrote still go out, which is the best an on-device recap
//  can do; if the week was empty, nothing is sent at all.
//

import Foundation
import UserNotifications

struct WeeklyRecapContent: Equatable {
    let billsAdvanced: Int
    let lawsEnacted: Int
    let representativeVotes: Int

    var isEmpty: Bool { billsAdvanced == 0 && lawsEnacted == 0 && representativeVotes == 0 }

    /// The notification body: only the parts that are non-zero, as sentences.
    var body: String {
        var parts: [String] = []
        if lawsEnacted > 0 {
            parts.append(lawsEnacted == 1
                ? String(localized: "1 bill became law.", comment: "Weekly recap notification sentence.")
                : String(localized: "\(lawsEnacted) bills became law.", comment: "Weekly recap notification sentence. Placeholder is a count of 2 or more."))
        }
        if billsAdvanced > 0 {
            parts.append(billsAdvanced == 1
                ? String(localized: "1 bill passed a chamber.", comment: "Weekly recap notification sentence.")
                : String(localized: "\(billsAdvanced) bills passed a chamber.", comment: "Weekly recap notification sentence. Placeholder is a count of 2 or more."))
        }
        if representativeVotes > 0 {
            parts.append(representativeVotes == 1
                ? String(localized: "Your representatives cast 1 vote.", comment: "Weekly recap notification sentence.")
                : String(localized: "Your representatives cast \(representativeVotes) votes.", comment: "Weekly recap notification sentence. Placeholder is a count of 2 or more."))
        }
        return parts.joined(separator: " ")
    }
}

enum WeeklyRecap {
    static let notificationIdentifier = "weeklyRecap"
    /// Sunday at 6 pm, in the user's own calendar and time zone.
    static let deliveryWeekday = 1
    static let deliveryHour = 18

    /// The week being summed up: the seven days ending at the next delivery.
    static func window(endingAt delivery: Date) -> DateInterval {
        DateInterval(start: delivery.addingTimeInterval(-7 * 86_400), end: delivery)
    }

    /// The next Sunday-6pm strictly after `now`.
    static func nextDelivery(after now: Date, calendar: Calendar = .current) -> Date {
        let components = DateComponents(hour: deliveryHour, minute: 0, second: 0, weekday: deliveryWeekday)
        return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(7 * 86_400)
    }

    /// Counts what happened inside `window`. A bill counts once, by where it
    /// stands now: enacted bills as laws, bills that cleared a chamber (or are
    /// with the president) as advanced. Defeated bills and committee churn
    /// aren't news. Members' votes are de-duplicated per member and measure.
    static func content(bills: [Bill], representatives: [Representative], window: DateInterval) -> WeeklyRecapContent {
        let recent = bills.filter { !$0.failed && window.contains($0.latestActionDate) }
        let laws = recent.filter { $0.status == .enacted }.count
        let advanced = recent.filter {
            $0.status == .passedHouse || $0.status == .passedSenate || $0.status == .toPresident
        }.count

        var seen = Set<String>()
        var votes = 0
        for representative in representatives {
            for vote in representative.keyVotes where window.contains(vote.date) {
                let key = "\(representative.id)|\(RepVoteNotifier.voteKey(for: vote))"
                if seen.insert(key).inserted { votes += 1 }
            }
        }
        return WeeklyRecapContent(billsAdvanced: advanced, lawsEnacted: laws, representativeVotes: votes)
    }

    /// Replaces the pending recap with one built from the latest data, or
    /// removes it when the category is off or the week has nothing to report.
    /// Never prompts for permission: a recap nobody asked for isn't worth a
    /// system dialog, so it only schedules once notifications are already on.
    @MainActor
    static func reschedule(bills: [Bill], representatives: [Representative], now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])

        guard NotificationCategory.weeklyRecap.isEnabled() else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let delivery = nextDelivery(after: now)
        let recap = content(bills: bills, representatives: representatives, window: window(endingAt: delivery))
        guard !recap.isEmpty else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "This week in Congress", comment: "Title of the weekly recap notification.")
        content.body = recap.body
        content.sound = .default

        let fireDate = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: delivery)
        let trigger = UNCalendarNotificationTrigger(dateMatching: fireDate, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: notificationIdentifier, content: content, trigger: trigger))
    }
}
