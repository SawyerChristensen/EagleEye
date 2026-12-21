//
//  PremiumFeatureTests.swift
//  EagleEyeTests
//
//  `nothingIsGatedUntilThePaywallSaysSo` FAILS ON PURPOSE the moment any
//  `PremiumFeature` is put behind Politica+. That is its job. Gating a feature
//  is a fine thing to do, but the paywall (`PoliticaPlusPaywallView.benefitList`)
//  and the App Store description must name it first — App Review reads the
//  paywall for the promises it makes. Once they do, update the expected set
//  below to match.
//

import Testing
import Foundation
@testable import Politica

@MainActor
struct PremiumFeatureTests {

    /// The features the paywall copy currently promises. Keep in step with
    /// `PoliticaPlusPaywallView.benefitList`.
    private let featuresThePaywallNames: Set<PremiumFeature> = []

    @Test func nothingIsGatedUntilThePaywallSaysSo() {
        let gated = Set(PremiumFeature.allCases.filter(\.requiresPoliticaPlus))
        #expect(
            gated == featuresThePaywallNames,
            "Gated features \(gated.map(\.rawValue).sorted()) don't match what the paywall names. Add them to PoliticaPlusPaywallView.benefitList and the App Store description, then update featuresThePaywallNames."
        )
    }

    @Test func freeFeaturesAreAvailableWithNoStoreAtAll() {
        for feature in PremiumFeature.allCases where !feature.requiresPoliticaPlus {
            #expect(feature.isAvailable(with: nil))
        }
    }

    /// While Politica+ isn't offered there is no way to buy it, so someone who
    /// hasn't must never meet a lock.
    #if DEBUG   // `previewLocked` is DEBUG-only
    @Test func nothingIsLockedWhilePoliticaPlusIsNotOffered() {
        guard !PoliticaPlusStore.isOffered else { return }
        let store = PoliticaPlusStore.previewLocked
        #expect(!store.hasOneTimeUnlock)
        #expect(store.isUnlocked)
        for feature in PremiumFeature.allCases {
            #expect(feature.isAvailable(with: store))
        }
    }
    #endif

    @Test func everyFeatureHasATitleAndSymbol() {
        for feature in PremiumFeature.allCases {
            #expect(!feature.title.isEmpty)
            #expect(!feature.systemImage.isEmpty)
        }
    }
}
