//
//  LocalNotifications.swift
//  EagleEye
//
//  Shared helper for posting the app's local notifications (new-law alerts and
//  bookmarked-bill status changes). Centralises permission handling so callers
//  don't each re-implement the request/authorize/post dance — and, crucially,
//  wait for authorization to resolve before posting, since a request added
//  before the user has answered the system prompt is silently discarded.
//

import Foundation
import UserNotifications

enum LocalNotifications {
    /// Whether iOS has yet to ask the user about notifications: the first-launch
    /// explainer (`NotificationPromptView`) only shows while this is true.
    static func isPermissionUndecided() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    /// Returns whether the app may currently post user-visible notifications,
    /// showing the system permission prompt once if the user hasn't been asked
    /// yet and awaiting their answer.
    @discardableResult
    static func ensureAuthorized() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    /// Posts an immediate local notification, first ensuring permission has been
    /// granted. A no-op when the user has declined notifications.
    static func post(title: String, body: String) async {
        guard await ensureAuthorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
