//
//  ReviewPromptTests.swift
//  EagleEyeTests
//
//  Pins when Politica asks for an App Store rating (`ReviewPrompt`):
//
//    • opens are counted from 1 and survive a relaunch;
//    • the first two opens never ask, the third and every one after do;
//    • the launch and each return from the background are opens, while going
//      inactive and back (Control Center, the app switcher) is not.
//

import Testing
import Foundation
import SwiftUI
@testable import Politica

@MainActor
struct ReviewPromptTests {

    private func freshDefaults() -> UserDefaults {
        let suite = "ReviewPromptTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func countsOpensFromOneAndKeepsThem() {
        let defaults = freshDefaults()
        #expect(ReviewPrompt.recordOpen(in: defaults) == 1)
        #expect(ReviewPrompt.recordOpen(in: defaults) == 2)
        #expect(ReviewPrompt.recordOpen(in: defaults) == 3)
        #expect(defaults.integer(forKey: ReviewPrompt.openCountKey) == 3)
    }

    @Test func asksFromTheThirdOpenOn() {
        #expect(!ReviewPrompt.shouldAsk(onOpen: 1))
        #expect(!ReviewPrompt.shouldAsk(onOpen: 2))
        #expect(ReviewPrompt.shouldAsk(onOpen: 3))
        #expect(ReviewPrompt.shouldAsk(onOpen: 4))
        #expect(ReviewPrompt.shouldAsk(onOpen: 250))
    }

    /// Feeds `phases` to a fresh tracker and returns which of them started an
    /// open. (`#expect` can't wrap the tracker's mutating call itself.)
    private func opens(_ phases: [ScenePhase]) -> [Bool] {
        var tracker = ReviewPrompt.OpenTracker()
        return phases.map { tracker.isNewOpen(enteringPhase: $0) }
    }

    @Test func theLaunchIsAnOpen() {
        #expect(opens([.inactive, .active]) == [false, true])
        #expect(opens([.active]) == [true])
    }

    @Test func aReturnFromTheBackgroundIsAnOpen() {
        #expect(opens([.active, .inactive, .background, .inactive, .active]) == [true, false, false, false, true])
    }

    @Test func goingInactiveAndBackIsNotAnOpen() {
        #expect(opens([.active, .inactive, .active]) == [true, false, false])
    }

    @Test func aBackgroundLaunchCountsOnlyOnceTheUserOpensIt() {
        // Background app refresh can start the app without showing it.
        #expect(opens([.background, .active, .active]) == [false, true, false])
    }
}
