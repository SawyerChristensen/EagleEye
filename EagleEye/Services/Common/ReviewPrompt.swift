//
//  ReviewPrompt.swift
//  EagleEye
//
//  When Politica asks for an App Store rating: five seconds into the user's
//  third open, then on every open after that. iOS decides whether the prompt
//  actually appears (at most three times in 365 days, and never for someone
//  who turned off In-App Ratings & Reviews), and the app has no way to tell
//  whether someone already rated it, so asking on every open past the third
//  leaves the pacing to Apple. `ContentView` drives it.
//

import SwiftUI

enum ReviewPrompt {
    /// The open on which the app first asks.
    static let firstAskingOpen = 3
    /// How long an open lasts before the app asks.
    static let delay: Duration = .seconds(5)

    static let openCountKey = "reviewPrompt.openCount"

    /// Counts one more open and returns the new total.
    @discardableResult
    static func recordOpen(in defaults: UserDefaults = .standard) -> Int {
        let count = defaults.integer(forKey: openCountKey) + 1
        defaults.set(count, forKey: openCountKey)
        return count
    }

    /// Whether to ask on the open with this count.
    static func shouldAsk(onOpen count: Int) -> Bool {
        count >= firstAskingOpen
    }

    /// DEBUG builds always show the system prompt when asked, which would land
    /// on every scripted screenshot, so they only ask under `-DebugReviewPrompt`.
    static var isEnabledInThisBuild: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-DebugReviewPrompt")
        #else
        true
        #endif
    }

    /// Turns scene-phase changes into opens: the first time the app turns
    /// active, and every return from the background. Going inactive and back
    /// (Control Center, a notification pulled down, a peek at the app
    /// switcher) is not an open.
    struct OpenTracker {
        private var hasBeenInBackground = true

        /// Whether turning to `phase` starts a new open.
        mutating func isNewOpen(enteringPhase phase: ScenePhase) -> Bool {
            switch phase {
            case .background:
                hasBeenInBackground = true
                return false
            case .active:
                guard hasBeenInBackground else { return false }
                hasBeenInBackground = false
                return true
            default:
                return false
            }
        }
    }
}
