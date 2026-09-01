//
//  RepresentativesView+EmptyState.swift
//  EagleEye
//
//  The "No representatives found" empty state for `RepresentativesView`, with
//  a manual ZIP-code fallback since Apple's location can be fuzzed for privacy
//  or otherwise resolve the wrong district.
//

import SwiftUI

extension RepresentativesView {
    /// Shown when the delegation failed to load (or came back empty), with a
    /// ZIP-code fallback since Apple's location can be fuzzed for privacy or
    /// otherwise resolve the wrong district.
    var noRepresentativesFound: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text("No representatives found")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if let onSubmitZIP {
                VStack(spacing: 10) {
                    Text("On vacation? Type in your home zip code to find your representatives:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    ZIPCodeField(onSubmit: onSubmitZIP)
                }
            }
        }
        .padding(.horizontal, 32)
    }
}
