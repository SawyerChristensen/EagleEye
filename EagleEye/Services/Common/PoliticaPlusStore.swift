//
//  PoliticaPlusStore.swift
//  EagleEye
//
//  Tracks whether the user subscribes to "Politica+", the app's premium tier
//  (state legislature info, other-countries info, live election coverage —
//  see the "Post Launch" to-do items that gate behind it).
//
//  Politica+ is an auto-renewable subscription sold in a single subscription
//  group with two durations (monthly / annual) and a free trial on first
//  subscribe. A subscriber holds at most one of the two at a time; switching
//  between them is an upgrade/downgrade Apple handles inside the group, so
//  the app only ever asks "is any plan in the group currently active?".
//
//  Alongside the group there is one non-consumable "Lifetime" unlock. It is
//  deliberately absent from the paywall — it exists so promo codes can be
//  handed out to friends and family, since Apple only issues promo codes for
//  products cleared for sale and only a non-consumable grants access
//  permanently. Redemption happens in the App Store app, not here; the
//  resulting transaction arrives through `Transaction.updates`. Anything that
//  merely asks "may this user see gated content?" should read `isUnlocked`,
//  which covers both routes.
//
//  ---------------------------------------------------------------------------
//  Testing purchases locally
//  ---------------------------------------------------------------------------
//  StoreKit 2 needs products to sell. A synthetic local StoreKit testing
//  configuration, `Politica.storekit` (repo root), is checked in and wired
//  into the shared `EagleEye` scheme's Run and Test actions, so the purchase
//  / restore / entitlement flow and every `PoliticaPlusGate` are exercisable
//  in the simulator today. It defines one subscription group whose product
//  IDs match `Plan` below.
//
//  The only remaining manual step is a human one: creating the real
//  "Politica+" subscription group, its two products, and the introductory
//  offer in App Store Connect before shipping. Until those exist, TestFlight
//  / production builds get no products from `Product.products(for:)` and
//  `isUnlocked` simply stays `false`.
//

import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class PoliticaPlusStore {
    /// The two durations Politica+ is sold in. Raw values are the App Store
    /// Connect product IDs and must match them exactly (and the local
    /// `.storekit` testing configuration — see the file header).
    enum Plan: String, CaseIterable, Identifiable, Sendable {
        case monthly = "Sawyer.EagleEye.PoliticaPlus.Monthly"
        case annual = "Sawyer.EagleEye.PoliticaPlus.Annual"

        var id: String { rawValue }
    }

    /// The non-consumable "Lifetime" unlock. Never offered on the paywall —
    /// see the file header. Not fetched via `Product.products(for:)` either,
    /// because the app never sells it; it only ever needs to *recognize* the
    /// entitlement once a promo code has been redeemed elsewhere.
    static let lifetimeProductID = "Sawyer.EagleEye.PoliticaPlus"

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

    private(set) var isUnlocked = false
    /// The loaded products, ordered `monthly` then `annual`. Empty until
    /// `loadProducts()` succeeds — which it never will until the App Store
    /// Connect products exist (see the file header).
    private(set) var products: [Product] = []
    private(set) var isLoadingProducts = false
    /// True when the user has never had a Politica+ subscription and so still
    /// qualifies for the introductory free trial. Eligibility is per
    /// subscription group, not per product.
    private(set) var isEligibleForIntroOffer = false

    /// True when the user holds the non-consumable Lifetime unlock. Implies
    /// `isUnlocked` and outranks any subscription state: there is nothing to
    /// renew, expire, or manage.
    private(set) var hasLifetimeUnlock = false

    /// The subscription plan currently entitling the user, if any. Nil for a
    /// Lifetime holder who never subscribed.
    private(set) var activePlan: Plan?
    /// When the current period ends. Nil when not subscribed.
    private(set) var expirationDate: Date?
    /// False once the user turns off auto-renew — they keep access until
    /// `expirationDate`, so this is the difference between "subscribed" and
    /// "subscribed and staying".
    private(set) var willAutoRenew = false

    var lastErrorDescription: String?

    /// Lives for the store's lifetime (itself app-lifetime, like the other
    /// `@Observable` stores), so no cancellation on teardown is needed.
    private var transactionListenerTask: Task<Void, Never>?

    init() {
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

    func product(for plan: Plan) -> Product? {
        products.first { $0.id == plan.rawValue }
    }

    /// Fetches both Politica+ products, if the subscription group is
    /// configured. Ordered `monthly` then `annual` so the paywall can render
    /// them without re-sorting.
    func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        lastErrorDescription = nil
        do {
            let fetched = try await Product.products(for: Plan.allCases.map(\.rawValue))
            products = Plan.allCases.compactMap { plan in
                fetched.first { $0.id == plan.rawValue }
            }
            await refreshIntroOfferEligibility()
        } catch {
            lastErrorDescription = error.localizedDescription
        }
    }

    /// Subscribes to `product`, updating `isUnlocked` on success.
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
    /// and revoked transactions; the explicit checks below make that contract
    /// visible rather than assumed.
    private func refreshEntitlement() async {
        var foundPlan: Plan?
        var foundExpiration: Date?
        var foundLifetime = false

        // No early exit: a user can hold both the Lifetime unlock and a
        // subscription, and Settings should describe them accurately.
        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result),
                  transaction.revocationDate == nil
            else { continue }

            if transaction.productID == Self.lifetimeProductID {
                foundLifetime = true
                continue
            }

            guard let plan = Plan(rawValue: transaction.productID) else { continue }
            if let expiration = transaction.expirationDate, expiration <= .now { continue }
            foundPlan = plan
            foundExpiration = transaction.expirationDate
        }

        hasLifetimeUnlock = foundLifetime
        activePlan = foundPlan
        expirationDate = foundExpiration
        isUnlocked = foundLifetime || foundPlan != nil
        await refreshRenewalState()
        await refreshIntroOfferEligibility()
    }

    /// Reads the subscription group's renewal info for `willAutoRenew`. Any
    /// failure here leaves access intact — it only affects the wording shown
    /// in Settings, never the gate.
    private func refreshRenewalState() async {
        guard activePlan != nil, let groupID = products.first?.subscription?.subscriptionGroupID else {
            willAutoRenew = false
            return
        }
        do {
            let statuses = try await Product.SubscriptionInfo.status(for: groupID)
            for status in statuses {
                guard let renewalInfo = try? checkVerified(status.renewalInfo) else { continue }
                willAutoRenew = renewalInfo.willAutoRenew
                return
            }
        } catch {
            // Non-fatal: leave the previous value rather than surfacing a
            // network hiccup as a purchase error.
            return
        }
        willAutoRenew = false
    }

    /// Trial eligibility is a property of the whole subscription group, so
    /// either product answers for both.
    private func refreshIntroOfferEligibility() async {
        guard let subscription = products.first?.subscription else {
            isEligibleForIntroOffer = false
            return
        }
        isEligibleForIntroOffer = await subscription.isEligibleForIntroOffer
    }

    /// Handles a transaction arriving outside a purchase we initiated: a
    /// renewal, a deferred "Ask to Buy" approval, a purchase made on another
    /// device, or a refund/revocation. Re-deriving from `currentEntitlements`
    /// rather than unlocking on the spot is what makes revocations and
    /// expirations actually take effect.
    private func handle(_ update: VerificationResult<Transaction>) async {
        guard let transaction = try? checkVerified(update) else { return }
        await transaction.finish()
        guard transaction.productID == Self.lifetimeProductID
                || Plan(rawValue: transaction.productID) != nil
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
            "Politica+ subscription could not be verified."
        }
    }
}
