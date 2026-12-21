//
//  PoliticaPlusPaywallView.swift
//  EagleEye
//
//  The paywall for "Politica+", presented as a sheet from any feature gated
//  behind `PoliticaPlusStore`. `PoliticaPlusGate` is the reusable wrapper
//  that presents this automatically for a locked section.
//
//  Politica+ is a one-time, non-consumable purchase, so this screen states
//  the price once and says plainly that it never renews — App Review reads a
//  paywall for the promises it makes, and "one-time" has to be true of the
//  product as well as the copy. The Terms of Use and Privacy Policy links are
//  still required for a paid-IAP paywall; don't trim `legalLinks`.
//
//  The auto-renewable-subscription version of this screen — plan picker,
//  free-trial framing, and the guideline 3.1.2 renewal disclosure — is kept
//  below in `// SUBSCRIPTION (DORMANT)` blocks. See the header of
//  `PoliticaPlusStore` for why, and for everything else that has to be
//  uncommented alongside them.
//

import StoreKit
import SwiftUI

struct PoliticaPlusPaywallView: View {
    let store: PoliticaPlusStore
    /// Called once `store.isUnlocked` becomes true after a purchase or
    /// restore, so the presenting screen can react (e.g. dismiss this sheet).
    var onUnlocked: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPurchasing = false
    /// Set when a purchase returns `.pending` (Ask to Buy), which resolves
    /// later and off-screen — without this the sheet would look inert.
    @State private var isShowingPendingNotice = false

    /// Apple's standard licence agreement for IAP. Used until the project
    /// publishes its own EULA, at which point this is the only line that
    /// needs to change.
    private let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    /// PLACEHOLDER — the canonical policy text now ships in-app as
    /// `PrivacyPolicyView` (Settings › Privacy). The remaining human step is to
    /// host a copy of that same text and point this URL at it before
    /// submission. The layout below is final; only this URL is provisional.
    private let privacyPolicyURL = URL(string: "https://example.com/politica/privacy-policy")

    private var product: Product? { store.unlockProduct }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    benefitList
                        .padding(.horizontal, 32)
                    priceCard
                        .padding(.horizontal, 24)
                }
                .padding(.top, 24)
                .padding(.bottom, 8)
            }
            .safeAreaInset(edge: .bottom) { purchaseFooter }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") { dismiss() }
                }
            }
        }
        .task { await store.loadProducts() }
    }

    private var header: some View {
        VStack(spacing: 16) {
            // Custom symbol (`Assets.xcassets/politica.plus.symbolset`), so
            // `Image(_:)` rather than `Image(systemName:)`. Its plus badge is
            // tagged "always pulses", so `.pulse` animates just the badge.
            Image("politica.plus")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .symbolEffect(.pulse, options: .repeat(.continuous), isActive: !reduceMotion)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Politica+")
                    .font(.title.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                Text("One purchase. Every legislature, not just your region's.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal)
        }
    }

    /// The gated surfaces, one scannable row each, in place of a single
    /// run-on value-proposition sentence. The lead-in makes clear that the
    /// legislature for the device's region is already free (see
    /// `HomeFeedLegislature.freeForCurrentRegion`) — Politica+ adds every
    /// other one on top of it.
    private var benefitList: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your region's national legislature is always free. Politica+ adds:")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            benefitRow(
                systemImage: "flag",
                text: "Every other national legislature — the U.S. Congress, UK, Canada, Ireland, Australia, Germany, Brazil, Netherlands, and Sweden — with members and bill feeds"
            )
            benefitRow(
                systemImage: "building.columns",
                text: "U.S. state legislature representatives and bill feeds"
            )
            benefitRow(
                systemImage: "globe",
                text: "World map: national leaders, legislatures, disputed borders, and country political-process profiles"
            )
            benefitRow(
                systemImage: "checkmark.seal",
                text: "Live election coverage while voting is underway"
            )
        }
    }

    private func benefitRow(systemImage: String, text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
        } icon: {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Price

    /// One product, so there is nothing to choose between — this states the
    /// price and the thing that makes it worth stating, that it is paid once.
    @ViewBuilder
    private var priceCard: some View {
        if let product {
            VStack(spacing: 4) {
                Text(product.displayPrice)
                    .font(.largeTitle.weight(.semibold))
                Text("One-time purchase — no subscription, never renews")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.tint, lineWidth: 2)
            )
            .accessibilityElement(children: .combine)
        } else {
            // No product means the App Store Connect product isn't reachable
            // (agreements incomplete, or offline). Say so instead of showing
            // an inert, unexplained disabled button.
            VStack(spacing: 12) {
                if store.isLoadingProducts {
                    ProgressView()
                } else {
                    Text("Politica+ couldn’t be loaded.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try Again") {
                        Task { await store.loadProducts() }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        }
    }

    // SUBSCRIPTION (DORMANT) — the monthly/annual picker this replaced, plus
    // the helpers only it used. See the file header.
    //
    // @State private var selectedPlan: PoliticaPlusStore.Plan = .annual
    // private var selectedProduct: Product? { store.product(for: selectedPlan) }
    //
    // @ViewBuilder
    // private var planPicker: some View {
    //     if store.products.isEmpty {
    //         VStack(spacing: 12) {
    //             if store.isLoadingProducts {
    //                 ProgressView()
    //             } else {
    //                 Text("Subscription options couldn’t be loaded.")
    //                     .font(.subheadline)
    //                     .foregroundStyle(.secondary)
    //                     .multilineTextAlignment(.center)
    //                 Button("Try Again") {
    //                     Task { await store.loadProducts() }
    //                 }
    //                 .buttonStyle(.bordered)
    //             }
    //         }
    //         .frame(maxWidth: .infinity)
    //         .padding(.vertical, 24)
    //     } else {
    //         VStack(spacing: 12) {
    //             ForEach(PoliticaPlusStore.Plan.allCases) { plan in
    //                 if let product = store.product(for: plan) {
    //                     planRow(plan: plan, product: product)
    //                 }
    //             }
    //         }
    //     }
    // }
    //
    // private func planRow(plan: PoliticaPlusStore.Plan, product: Product) -> some View {
    //     let isSelected = selectedPlan == plan
    //     return Button {
    //         selectedPlan = plan
    //     } label: {
    //         HStack(spacing: 12) {
    //             Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
    //                 .font(.title3)
    //                 .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    //
    //             VStack(alignment: .leading, spacing: 2) {
    //                 Text(planTitle(plan))
    //                     .font(.headline)
    //                 if let detail = planDetail(plan: plan, product: product) {
    //                     Text(detail)
    //                         .font(.footnote)
    //                         .foregroundStyle(.secondary)
    //                 }
    //             }
    //
    //             Spacer()
    //
    //             if let badge = savingsBadge(for: plan) {
    //                 Text(badge)
    //                     .font(.caption.weight(.semibold))
    //                     .padding(.horizontal, 8)
    //                     .padding(.vertical, 4)
    //                     .background(.tint, in: Capsule())
    //                     .foregroundStyle(.white)
    //             }
    //         }
    //         .padding()
    //         .background(
    //             RoundedRectangle(cornerRadius: 12)
    //                 .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), lineWidth: isSelected ? 2 : 1)
    //         )
    //         .contentShape(RoundedRectangle(cornerRadius: 12))
    //     }
    //     .buttonStyle(.plain)
    //     .accessibilityElement(children: .combine)
    //     .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    // }
    //
    // private func planTitle(_ plan: PoliticaPlusStore.Plan) -> LocalizedStringKey {
    //     switch plan {
    //     case .monthly: "Monthly"
    //     case .annual: "Annual"
    //     }
    // }
    //
    // /// Price line for a plan: the charge per period, plus the per-month
    // /// equivalent for the annual plan so the two are comparable at a glance.
    // private func planDetail(plan: PoliticaPlusStore.Plan, product: Product) -> String? {
    //     switch plan {
    //     case .monthly:
    //         return "\(product.displayPrice) per month"
    //     case .annual:
    //         let perMonth = (product.price / 12).formatted(product.priceFormatStyle)
    //         return "\(product.displayPrice) per year — \(perMonth)/month"
    //     }
    // }
    //
    // /// "Save N%" on the annual plan, computed from the two live prices rather
    // /// than hardcoded, so it stays honest if either price changes in ASC.
    // private func savingsBadge(for plan: PoliticaPlusStore.Plan) -> String? {
    //     guard plan == .annual,
    //           let monthly = store.product(for: .monthly)?.price,
    //           let annual = store.product(for: .annual)?.price,
    //           monthly > 0
    //     else { return nil }
    //     let yearlyAtMonthlyRate = monthly * 12
    //     guard yearlyAtMonthlyRate > annual else { return nil }
    //     let saved = (yearlyAtMonthlyRate - annual) / yearlyAtMonthlyRate
    //     let percent = Int((saved as NSDecimalNumber).doubleValue * 100)
    //     guard percent > 0 else { return nil }
    //     return "Save \(percent)%"
    // }

    // MARK: - Purchase

    private var purchaseFooter: some View {
        VStack(spacing: 12) {
            if isPurchasing {
                ProgressView()
                    .frame(height: 44)
            } else {
                Button {
                    Task { await buy() }
                } label: {
                    Text(purchaseButtonTitle)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(product == nil)

                Button("Restore Purchases") {
                    Task {
                        await store.restorePurchases()
                        if store.isUnlocked {
                            onUnlocked()
                            dismiss()
                        }
                    }
                }
                .buttonStyle(.bordered)
            }

            if isShowingPendingNotice {
                Text("Your request needs approval before Politica+ unlocks. You can close this — it’ll unlock automatically once approved.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if let lastErrorDescription = store.lastErrorDescription {
                Text(lastErrorDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            purchaseDisclosure
            legalLinks
        }
        .padding(.horizontal, 32)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private func buy() async {
        guard let product else { return }
        isPurchasing = true
        isShowingPendingNotice = false
        let outcome = await store.purchase(product)
        isPurchasing = false

        switch outcome {
        case .unlocked:
            Haptics.success()
            onUnlocked()
            dismiss()
        case .pending:
            isShowingPendingNotice = true
        case .failed:
            Haptics.warning()
        case .cancelled:
            break
        }
    }

    /// `LocalizedStringKey`, not `String` — interpolating the price into a
    /// plain `String` would hand `Text` an already-formed literal and skip
    /// the string catalog entirely.
    private var purchaseButtonTitle: LocalizedStringKey {
        guard let product else { return "Unlock Politica+" }
        return "Unlock Politica+ — \(product.displayPrice)"
    }

    /// What the buyer is actually agreeing to. Short, because a one-time
    /// purchase has no renewal terms to spell out — the point worth making is
    /// that it is bought once and shared with the family group.
    @ViewBuilder
    private var purchaseDisclosure: some View {
        if let product {
            Text("\(product.displayPrice), charged once to your Apple Account. Politica+ never renews and is shared with your Family Sharing group. Restore it on your other devices at any time.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // SUBSCRIPTION (DORMANT) — guideline 3.1.2's required renewal terms and
    // the free-trial wording that went with them. See the file header.
    //
    // private var purchaseButtonTitle: String {
    //     guard let product = selectedProduct else { return "Subscribe" }
    //     if let trial = trialDescription(for: product) {
    //         return "Start \(trial) Free Trial"
    //     }
    //     return "Subscribe — \(product.displayPrice)"
    // }
    //
    // /// The introductory offer's length ("7-Day", "1-Month"), or nil when the
    // /// user has already used their trial for this subscription group.
    // private func trialDescription(for product: Product) -> String? {
    //     guard store.isEligibleForIntroOffer,
    //           let offer = product.subscription?.introductoryOffer,
    //           offer.paymentMode == .freeTrial
    //     else { return nil }
    //     return "\(offer.period.value)-\(unitName(offer.period.unit))"
    // }
    //
    // private func unitName(_ unit: Product.SubscriptionPeriod.Unit) -> String {
    //     switch unit {
    //     case .day: "Day"
    //     case .week: "Week"
    //     case .month: "Month"
    //     case .year: "Year"
    //     @unknown default: "Period"
    //     }
    // }
    //
    // @ViewBuilder
    // private var renewalDisclosure: some View {
    //     if let product = selectedProduct {
    //         let period = selectedPlan == .monthly ? "month" : "year"
    //         Group {
    //             if let trial = trialDescription(for: product) {
    //                 Text("\(trial) free, then \(product.displayPrice) per \(period). Payment is charged to your Apple Account. The subscription renews automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel in Settings.")
    //             } else {
    //                 Text("\(product.displayPrice) per \(period). Payment is charged to your Apple Account. The subscription renews automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel in Settings.")
    //             }
    //         }
    //         .font(.caption2)
    //         .foregroundStyle(.secondary)
    //         .multilineTextAlignment(.center)
    //     }
    // }

    /// Terms of Use (EULA) + Privacy Policy — App Store review requires a
    /// paid-IAP paywall to surface both.
    @ViewBuilder
    private var legalLinks: some View {
        HStack(spacing: 4) {
            if let termsOfUseURL {
                Link("Terms of Use", destination: termsOfUseURL)
            }
            if termsOfUseURL != nil && privacyPolicyURL != nil {
                Text("·")
                    .accessibilityHidden(true)
            }
            if let privacyPolicyURL {
                Link("Privacy Policy", destination: privacyPolicyURL)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

/// Wraps a premium feature: shows `content` when `store.isUnlocked` is true,
/// otherwise a locked placeholder that presents `PoliticaPlusPaywallView` on
/// tap. Every section gated behind Politica+ reuses this instead of building
/// its own lock screen.
struct PoliticaPlusGate<Content: View>: View {
    let store: PoliticaPlusStore
    let title: LocalizedStringKey
    let systemImage: String
    @ViewBuilder let content: () -> Content

    @State private var isPresentingPaywall = false

    var body: some View {
        if store.isUnlocked {
            content()
        } else {
            Button {
                isPresentingPaywall = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: systemImage)
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("Unlock with Politica+")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding()
                .cardBackground()
                .contentShape(AppCard.shape)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            .sheet(isPresented: $isPresentingPaywall) {
                PoliticaPlusPaywallView(store: store)
            }
        }
    }
}

#Preview("Paywall") {
    PoliticaPlusPaywallView(store: PoliticaPlusStore())
}

#if DEBUG
// `.previewLocked` exists only in DEBUG, and a #Preview is still compiled in a
// Release build, so this one has to be fenced off like its helper.
#Preview("Locked Gate") {
    // Previews are DEBUG builds, where the store unlocks everything by
    // default — hence `.previewLocked`, or this shows the unlocked branch.
    PoliticaPlusGate(
        store: .previewLocked,
        title: "State Legislature",
        systemImage: "building.columns.fill"
    ) {
        Text("Unlocked content")
    }
    .padding()
}
#endif
