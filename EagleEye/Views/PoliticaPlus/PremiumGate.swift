//
//  PremiumGate.swift
//  EagleEye
//
//  Wraps a feature's UI so it shows normally when the feature is available and
//  as a compact "Unlock with Politica+" card when `PremiumFeature` says it's
//  gated and the user hasn't bought the unlock. With every feature currently
//  free, this is a pass-through — it exists so that gating one later touches
//  `PremiumFeature.requiresPoliticaPlus` and nothing else.
//

import SwiftUI

struct PremiumGate<Content: View>: View {
    let feature: PremiumFeature
    @ViewBuilder let content: () -> Content

    @Environment(PoliticaPlusStore.self) private var store: PoliticaPlusStore?

    var body: some View {
        if feature.isAvailable(with: store) {
            content()
        } else {
            LockedFeatureCard(feature: feature, store: store)
        }
    }
}

/// The stand-in shown for a gated feature: what it is, and a way to unlock it.
struct LockedFeatureCard: View {
    let feature: PremiumFeature
    let store: PoliticaPlusStore?

    @State private var isPaywallPresented = false

    var body: some View {
        Button {
            isPaywallPresented = store != nil
        } label: {
            HStack(spacing: 12) {
                Image(systemName: feature.systemImage)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(feature.title)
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
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .sheet(isPresented: $isPaywallPresented) {
            if let store {
                PoliticaPlusPaywallView(store: store) { isPaywallPresented = false }
            }
        }
    }
}
