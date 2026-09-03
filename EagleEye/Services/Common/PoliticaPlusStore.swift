//
//  PoliticaPlusStore.swift
//  EagleEye
//
//  Tracks whether the user owns "Politica+", the app's single non-consumable
//  unlock for premium sections (state legislature info, other-countries info,
//  live election coverage — see the "Post Launch" to-do items that gate
//  behind it).
//
//  ---------------------------------------------------------------------------
//  Testing purchases locally
//  ---------------------------------------------------------------------------
//  StoreKit 2 needs a product to sell. A synthetic local StoreKit testing
//  configuration, `Politica.storekit` (repo root), is checked in and wired
//  into the shared `EagleEye` scheme's Run and Test actions, so the purchase
//  / restore / entitlement flow and every `PoliticaPlusGate` are exercisable
//  in the simulator today. It defines one non-consumable whose product ID
//  matches `PoliticaPlusStore.productID` below.
//
//  The only remaining manual step is a human one: creating the real
//  "Politica+" non-consumable (and its pricing) in App Store Connect before
//  shipping. Until that exists, TestFlight / production builds get no product
//  from `Product.products(for:)` and `isUnlocked` simply stays `false`.
//

import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class PoliticaPlusStore {
    /// Non-consumable product ID for the single "Politica+" unlock. Must
    /// match the product configured in App Store Connect (or a local
    /// `.storekit` testing configuration — see the file header).
    static let productID = "Sawyer.EagleEye.politicaplus"

    private(set) var isUnlocked = false
    private(set) var product: Product?
    private(set) var isLoadingProduct = false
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
            await self?.loadProduct()
            await self?.refreshEntitlement()
        }
    }

    /// Fetches the storefront's "Politica+" product, if one is configured.
    func loadProduct() async {
        isLoadingProduct = true
        defer { isLoadingProduct = false }
        do {
            let products = try await Product.products(for: [Self.productID])
            product = products.first
        } catch {
            lastErrorDescription = error.localizedDescription
        }
    }

    /// Buys "Politica+", updating `isUnlocked` on success.
    func purchase() async {
        guard let product else { return }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                await handle(verification)
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            lastErrorDescription = error.localizedDescription
        }
    }

    /// Re-syncs with App Store-held purchases (e.g. after a reinstall).
    func restorePurchases() async {
        do {
            try await AppStore.sync()
        } catch {
            lastErrorDescription = error.localizedDescription
        }
        await refreshEntitlement()
    }

    /// Re-derives `isUnlocked` from the device's current entitlements.
    private func refreshEntitlement() async {
        for await result in Transaction.currentEntitlements {
            if let transaction = try? checkVerified(result), transaction.productID == Self.productID {
                isUnlocked = true
                return
            }
        }
        isUnlocked = false
    }

    private func handle(_ update: VerificationResult<Transaction>) async {
        guard let transaction = try? checkVerified(update) else { return }
        if transaction.productID == Self.productID {
            isUnlocked = true
        }
        await transaction.finish()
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
