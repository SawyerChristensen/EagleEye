//
//  PoliticaPlusPaywallView.swift
//  EagleEye
//
//  The paywall for "Politica+", presented as a sheet from any feature gated
//  behind `PoliticaPlusStore`. `PoliticaPlusGate` is the reusable wrapper
//  that presents this automatically for a locked section.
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

    /// Apple's standard licence agreement for auto-renewable / non-consumable
    /// IAP. Used until the project publishes its own EULA, at which point this
    /// is the only line that needs to change.
    private let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    /// PLACEHOLDER — the canonical policy text now ships in-app as
    /// `PrivacyPolicyView` (Settings › Privacy). The remaining human step is to
    /// host a copy of that same text and point this URL at it before
    /// submission. The layout below is final; only this URL is provisional.
    private let privacyPolicyURL = URL(string: "https://example.com/politica/privacy-policy")

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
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

                    Text("One purchase unlocks:")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal)

                benefitList
                    .padding(.horizontal, 32)

                Spacer()

                VStack(spacing: 12) {
                    if isPurchasing {
                        ProgressView()
                    } else {
                        Button {
                            Task {
                                isPurchasing = true
                                await store.purchase()
                                isPurchasing = false
                                if store.isUnlocked {
                                    Haptics.success()
                                    onUnlocked()
                                    dismiss()
                                } else if store.lastErrorDescription != nil {
                                    Haptics.warning()
                                }
                            }
                        } label: {
                            Text(purchaseButtonTitle)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.product == nil)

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

                    if let lastErrorDescription = store.lastErrorDescription {
                        Text(lastErrorDescription)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    legalLinks
                }
                .padding(.horizontal, 32)
                .padding(.bottom)
            }
            .padding(.top, 40)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") { dismiss() }
                }
            }
        }
        .task { await store.loadProduct() }
    }

    /// The gated surfaces, one scannable row each, in place of a single
    /// run-on value-proposition sentence.
    private var benefitList: some View {
        VStack(alignment: .leading, spacing: 16) {
            benefitRow(
                systemImage: "building.columns",
                text: "State legislature representatives and bill feeds"
            )
            benefitRow(
                systemImage: "globe",
                text: "World map: national leaders, legislatures, disputed borders, and country political-process profiles"
            )
            benefitRow(
                systemImage: "flag",
                text: "International legislatures — UK, Canada, Ireland, and Australia members and bills"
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

    private var purchaseButtonTitle: String {
        if let price = store.product?.displayPrice {
            return "Unlock Politica+ — \(price)"
        }
        return "Unlock Politica+"
    }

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
                VStack(spacing: 8) {
                    Image(systemName: systemImage)
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.headline)
                    Text("Unlock with Politica+")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
            .buttonStyle(.plain)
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

#Preview("Locked Gate") {
    PoliticaPlusGate(
        store: PoliticaPlusStore(),
        title: "State Legislature",
        systemImage: "building.columns.fill"
    ) {
        Text("Unlocked content")
    }
    .padding()
}
