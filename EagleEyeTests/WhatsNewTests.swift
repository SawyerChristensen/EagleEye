//
//  WhatsNewTests.swift
//  EagleEyeTests
//
//  Pins who sees the "What's New" sheet: existing users once per edition, and
//  brand-new users never (not now, and not on their next launch).
//

import Testing
import Foundation
@testable import Politica

struct WhatsNewTests {

    private func freshDefaults() -> UserDefaults {
        let name = "WhatsNewTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func existingUserSeesItOncePerEdition() {
        let defaults = freshDefaults()
        #expect(WhatsNew.shouldPresent(hadCompletedOnboardingAtLaunch: true, defaults: defaults))
        WhatsNew.markSeen(in: defaults)
        #expect(!WhatsNew.shouldPresent(hadCompletedOnboardingAtLaunch: true, defaults: defaults))
    }

    @Test func aPreviousEditionDoesNotSuppressThisOne() {
        let defaults = freshDefaults()
        defaults.set("some-older-edition", forKey: WhatsNew.seenEditionKey)
        #expect(WhatsNew.shouldPresent(hadCompletedOnboardingAtLaunch: true, defaults: defaults))
    }

    @Test func newUserNeverSeesItNowOrNextLaunch() {
        let defaults = freshDefaults()
        #expect(!WhatsNew.shouldPresent(hadCompletedOnboardingAtLaunch: false, defaults: defaults))
        // Next launch they've finished onboarding — still nothing to show.
        #expect(!WhatsNew.shouldPresent(hadCompletedOnboardingAtLaunch: true, defaults: defaults))
    }

    @Test func highlightsHaveUniqueIdentities() {
        let ids = WhatsNew.highlights.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(!ids.isEmpty)
    }
}
