//
//  PremiumFeature.swift
//  EagleEye
//
//  The one place that decides which of the app's newer features sit behind
//  Politica+. Every entry point asks `PremiumFeature.isAvailable(with:)` (usually
//  through `PremiumGate`), so moving a feature behind the paywall — or back out —
//  is a one-line change in `requiresPoliticaPlus` below.
//
//  EVERYTHING HERE IS CURRENTLY FREE. That is deliberate: what Politica+ includes
//  is the owner's pricing decision, not an engineering one (see `TO DO_human.md`).
//  Before flipping any of these to `true`:
//    • name the feature in `PoliticaPlusPaywallView.benefitList` and in the App
//      Store description — App Review reads the paywall for the promises it
//      makes, and a gate the paywall doesn't mention is a rejection risk;
//    • update `PremiumFeatureTests`, which fails on purpose to make sure that
//      happened.
//
//  Deliberately *not* listed, and recommended to stay free: bill stances and
//  Contact Your Reps. They're the civic core, and stances are what make the
//  scorecard worth unlocking.
//

import Foundation

enum PremiumFeature: String, CaseIterable, Identifiable {
    /// On-device "Explain in Plain English" on a bill.
    case plainEnglishExplainer
    /// Your Scorecard and its share image.
    case scorecard
    /// Compare two members side by side.
    case compareMembers
    /// Find a Member search across all of Congress.
    case memberSearch
    /// Following policy areas: the feed filter and milestone alerts.
    case followedTopics

    var id: String { rawValue }

    /// Whether this feature needs Politica+. All `false` today — see the header.
    var requiresPoliticaPlus: Bool {
        switch self {
        case .plainEnglishExplainer: false
        case .scorecard: false
        case .compareMembers: false
        case .memberSearch: false
        case .followedTopics: false
        }
    }

    /// The single question every entry point asks. A missing store (previews, a
    /// stack that doesn't inject one) can't prove a purchase, so a gated
    /// feature stays locked there; a free one is always available.
    @MainActor
    func isAvailable(with store: PoliticaPlusStore?) -> Bool {
        !requiresPoliticaPlus || store?.isUnlocked == true
    }

    var title: String {
        switch self {
        case .plainEnglishExplainer: String(localized: "Explain in Plain English")
        case .scorecard: String(localized: "Your Scorecard")
        case .compareMembers: String(localized: "Compare Members")
        case .memberSearch: String(localized: "Find a Member")
        case .followedTopics: String(localized: "Topics You Follow")
        }
    }

    var systemImage: String {
        switch self {
        case .plainEnglishExplainer: "sparkles"
        case .scorecard: "person.fill.checkmark"
        case .compareMembers: "person.2"
        case .memberSearch: "magnifyingglass"
        case .followedTopics: "star"
        }
    }
}
