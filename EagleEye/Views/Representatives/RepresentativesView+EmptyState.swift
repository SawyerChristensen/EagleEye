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
        VStack(spacing: 20) {
            ContentUnavailableView {
                Label("No Representatives Found", systemImage: "person.2.slash")
            } description: {
                if let statusMessage {
                    Text(statusMessage)
                }
            } actions: {
                // A plain retry alongside the ZIP fallback: the non-scrolling
                // empty state can't be pulled to refresh, so re-run the same
                // cached-location resolve that `onRefresh` (pull-to-refresh) uses.
                if let onRefresh {
                    Button("Try Again") {
                        Task { await onRefresh() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if let onSubmitZIP {
                VStack(spacing: 10) {
                    Text("Enter your home ZIP code to find your representatives.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    ZIPCodeField(onSubmit: onSubmitZIP)
                }
                .padding(.horizontal, 32)
                .readableContentWidth(480)
            }
        }
    }
}
