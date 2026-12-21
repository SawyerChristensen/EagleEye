//
//  PoliticaPlusStore.swift
//  EagleEye
//
//  Tracks whether the user has unlocked "Politica+", the app's premium tier
//  (state legislature info, other-countries info, live election coverage —
//  see the "Post Launch" to-do items that gate behind it).
//
//  Politica+ is a single non-consumable in-app purchase: buy once, unlocked
//  forever, family shareable. There is deliberately no subscription while the
//  gated catalogue is still small — a recurring charge has to be earned by a
//  steady stream of new content, and today there isn't one.
//
//  The same non-consumable is what App Store promo codes are issued against,
//  so codes handed to friends and family redeem in the App Store app and
//  arrive here through `Transaction.updates` like any other purchase.
//
//  ---------------------------------------------------------------------------
//  The dormant subscription
//  ---------------------------------------------------------------------------
//  The subscription implementation this file used to be is preserved below in
//  `// SUBSCRIPTION (DORMANT)` blocks rather than deleted, because the App
//  Store Connect subscription group (Politica+ Monthly / Annual, with a
//  two-week free trial) still exists and the plan is to switch to it once
//  there is enough content to justify it. Reviving it means uncommenting
//  those blocks here, in `PoliticaPlusPaywallView`, and in `SettingsView`
//  (search for the same marker), then deciding what the one-time buyers keep
//  — the honest answer being "everything they already paid for", which is why
//  `hasOneTimeUnlock` is tracked separately from `isUnlocked`.
//
//  ---------------------------------------------------------------------------
//  Testing purchases locally
//  ---------------------------------------------------------------------------
//  StoreKit 2 needs products to sell. A synthetic local StoreKit testing
//  configuration, `Politica.storekit` (repo root), is checked in and wired
//  into the shared `EagleEye` scheme's Run and Test actions, so the purchase
//  / restore / entitlement flow and every `PoliticaPlusGate` are exercisable
//  in the simulator. It defines the non-consumable whose ID is
//  `unlockProductID` below (and, unused for now, the dormant subscription
//  group).
//
//  Simpler still: DEBUG builds unlock everything by default — see
//  `debugUnlocksEverything`.
//

import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class PoliticaPlusStore {
    /// Whether this release offers Politica+ at all.
    ///
    /// Parked for 1.1 (owner, 2026-12-20). While this is `false` nothing the
    /// user can reach mentions Politica+: every gate is open, Settings and the
    /// privacy policy leave it out, and the store never contacts the App Store.
    /// The purchase code stays compiled so that offering it again starts with
    /// this one line; `TO DO_agent.md` lists what else has to be true first.
    nonisolated static let isOffered = false

    /// The one-time Politica+ unlock. Raw value is the App Store Connect
    /// product ID and must match it exactly (and the local `.storekit`
    /// testing configuration — see the file header).
    static let unlockProductID = "Sawyer.EagleEye.PoliticaPlus"

    // SUBSCRIPTION (DORMANT) — see the file header.
    //
    // /// The two durations Politica+ was sold in. Raw values are the App
    // /// Store Connect product IDs and must match them exactly.
    // enum Plan: String, CaseIterable, Identifiable, Sendable {
    //     case monthly = "Sawyer.EagleEye.PoliticaPlus.Monthly"
    //     case annual = "Sawyer.EagleEye.PoliticaPlus.Annual"
    //
    //     var id: String { rawValue }
    // }

    /// What a `purchase(_:)` attempt actually did, so the paywall can react
    /// to each case rather than inferring from `isUnlocked` alone — in
    /// particular `.pending`, which succeeds later and off-screen.
    enum PurchaseOutcome {
        /// Bought and verified; `isUnlocked` is now true.
        case unlocked
        /// Awaiting approval (Ask to Buy / Screen Time). Resolves later via
        /// `Transaction.updates`, possibly after the app has been quit.
        case pending
        /// Dismissed the App Store sheet.
        case cancelled
        /// Failed or could not be verified; see `lastErrorDescription`.
        case failed
    }

    #if DEBUG
    /// Whether a DEBUG build should behave as though Politica+ were bought.
    ///
    /// Defaults to `true` so day-to-day development never has to walk the
    /// paywall. Flip it — either by changing `debugUnlocksEverythingDefault`
    /// below, or at runtime with the DEBUG-only switch in Settings ›
    /// Politica+ — to see the app exactly as someone who hasn't paid does.
    /// It has no effect whatsoever in Release builds.
    private(set) var debugUnlocksEverything: Bool

    /// Flips the DEBUG override and remembers it, so the choice survives a
    /// relaunch rather than resetting every time the app is rebuilt.
    func setDebugUnlocksEverything(_ isOn: Bool) {
        debugUnlocksEverything = isOn
        UserDefaults.standard.set(isOn, forKey: Self.debugUnlockKey)
    }

    /// What `debugUnlocksEverything` starts at on a fresh install, or after
    /// the `-ResetAppState` launch argument wipes the domain.
    static let debugUnlocksEverythingDefault = true
    private static let debugUnlockKey = "debugUnlocksEverything"

    /// A store that behaves like someone who hasn't bought Politica+, for
    /// previewing locked UI without persisting the choice the way
    /// `setDebugUnlocksEverything(_:)` deliberately does.
    static var previewLocked: PoliticaPlusStore {
        let store = PoliticaPlusStore()
        store.debugUnlocksEverything = false
        return store
    }
    #endif

    /// Whether gated content should be shown. The single question every
    /// feature gate asks — nothing outside this file should care *why* it is
    /// true.
    var isUnlocked: Bool {
        guard Self.isOffered else { return true }
        #if DEBUG
        if debugUnlocksEverything { return true }
        #endif
        return hasOneTimeUnlock
    }

    /// True when the user actually holds the non-consumable. Distinct from
    /// `isUnlocked`, which a DEBUG build can force — and which a future
    /// subscription would also satisfy.
    private(set) var hasOneTimeUnlock = false

    /// The loaded product, or nil until `loadProducts()` succeeds — which it
    /// won't if the App Store Connect product is unreachable (agreements
    /// incomplete, offline, or a build with no StoreKit configuration).
    private(set) var unlockProduct: Product?
    private(set) var isLoadingProducts = false

    // SUBSCRIPTION (DORMANT) — see the file header.
    //
    // /// The loaded products, ordered `monthly` then `annual`.
    // private(set) var products: [Product] = []
    // /// True when the user has never had a Politica+ subscription and so
    // /// still qualifies for the introductory free trial. Eligibility is per
    // /// subscription group, not per product.
    // private(set) var isEligibleForIntroOffer = false
    // /// The subscription plan currently entitling the user, if any.
    // private(set) var activePlan: Plan?
    // /// When the current period ends. Nil when not subscribed.
    // private(set) var expirationDate: Date?
    // /// False once the user turns off auto-renew — they keep access until
    // /// `expirationDate`, so this is the difference between "subscribed" and
    // /// "subscribed and staying".
    // private(set) var willAutoRenew = false

    var lastErrorDescription: String?

    /// Lives for the store's lifetime (itself app-lifetime, like the other
    /// `@Observable` stores), so no cancellation on teardown is needed.
    private var transactionListenerTask: Task<Void, Never>?

    init() {
        #if DEBUG
        debugUnlocksEverything = UserDefaults.standard.object(forKey: Self.debugUnlockKey) as? Bool
            ?? Self.debugUnlocksEverythingDefault
        #endif
        guard Self.isOffered else { return }
        transactionListenerTask = Task { [weak self] in
            for await update in Transaction.updates {
                await self?.handle(update)
            }
        }
        Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshEntitlement()
        }
    }

    /// Fetches the Politica+ unlock, if the product is configured.
    func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        lastErrorDescription = nil
        do {
            let fetched = try await Product.products(for: [Self.unlockProductID])
            unlockProduct = fetched.first { $0.id == Self.unlockProductID }

            // SUBSCRIPTION (DORMANT) — fetch the group instead:
            // let fetched = try await Product.products(for: Plan.allCases.map(\.rawValue))
            // products = Plan.allCases.compactMap { plan in
            //     fetched.first { $0.id == plan.rawValue }
            // }
            // await refreshIntroOfferEligibility()
        } catch {
            lastErrorDescription = error.localizedDescription
        }
    }

    /// Buys `product`, updating `isUnlocked` on success.
    @discardableResult
    func purchase(_ product: Product) async -> PurchaseOutcome {
        lastErrorDescription = nil
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard let transaction = try? checkVerified(verification) else {
                    lastErrorDescription = StoreError.failedVerification.errorDescription
                    return .failed
                }
                await transaction.finish()
                await refreshEntitlement()
                return isUnlocked ? .unlocked : .failed
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            lastErrorDescription = error.localizedDescription
            return .failed
        }
    }

    /// Re-syncs with App Store-held purchases (e.g. after a reinstall).
    func restorePurchases() async {
        lastErrorDescription = nil
        do {
            try await AppStore.sync()
        } catch {
            lastErrorDescription = error.localizedDescription
        }
        await refreshEntitlement()
    }

    /// Re-derives every entitlement-backed property from the device's current
    /// entitlements. `Transaction.currentEntitlements` already omits expired
    /// and revoked transactions; the explicit revocation check below makes
    /// that contract visible rather than assumed.
    private func refreshEntitlement() async {
        var foundUnlock = false

        // SUBSCRIPTION (DORMANT):
        // var foundPlan: Plan?
        // var foundExpiration: Date?

        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result),
                  transaction.revocationDate == nil
            else { continue }

            if transaction.productID == Self.unlockProductID {
                foundUnlock = true
                continue
            }

            // SUBSCRIPTION (DORMANT):
            // guard let plan = Plan(rawValue: transaction.productID) else { continue }
            // if let expiration = transaction.expirationDate, expiration <= .now { continue }
            // foundPlan = plan
            // foundExpiration = transaction.expirationDate
        }

        hasOneTimeUnlock = foundUnlock

        // SUBSCRIPTION (DORMANT):
        // activePlan = foundPlan
        // expirationDate = foundExpiration
        // await refreshRenewalState()
        // await refreshIntroOfferEligibility()
    }

    // SUBSCRIPTION (DORMANT) — see the file header.
    //
    // /// Reads the subscription group's renewal info for `willAutoRenew`. Any
    // /// failure here leaves access intact — it only affects the wording shown
    // /// in Settings, never the gate.
    // private func refreshRenewalState() async {
    //     guard activePlan != nil, let groupID = products.first?.subscription?.subscriptionGroupID else {
    //         willAutoRenew = false
    //         return
    //     }
    //     do {
    //         let statuses = try await Product.SubscriptionInfo.status(for: groupID)
    //         for status in statuses {
    //             guard let renewalInfo = try? checkVerified(status.renewalInfo) else { continue }
    //             willAutoRenew = renewalInfo.willAutoRenew
    //             return
    //         }
    //     } catch {
    //         // Non-fatal: leave the previous value rather than surfacing a
    //         // network hiccup as a purchase error.
    //         return
    //     }
    //     willAutoRenew = false
    // }
    //
    // /// Trial eligibility is a property of the whole subscription group, so
    // /// either product answers for both.
    // private func refreshIntroOfferEligibility() async {
    //     guard let subscription = products.first?.subscription else {
    //         isEligibleForIntroOffer = false
    //         return
    //     }
    //     isEligibleForIntroOffer = await subscription.isEligibleForIntroOffer
    // }

    /// Handles a transaction arriving outside a purchase we initiated: a
    /// redeemed promo code, a deferred "Ask to Buy" approval, a purchase made
    /// on another device, or a refund/revocation. Re-deriving from
    /// `currentEntitlements` rather than unlocking on the spot is what makes
    /// revocations actually take effect.
    private func handle(_ update: VerificationResult<Transaction>) async {
        guard let transaction = try? checkVerified(update) else { return }
        await transaction.finish()
        guard transaction.productID == Self.unlockProductID
                // SUBSCRIPTION (DORMANT):
                // || Plan(rawValue: transaction.productID) != nil
        else { return }
        await refreshEntitlement()
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreError.failedVerification
        case .verified(let safe):
            return safe
        }
    }

    enum StoreError: LocalizedError {
        case failedVerification

        var errorDescription: String? {
            "Politica+ purchase could not be verified."
        }
    }
}
