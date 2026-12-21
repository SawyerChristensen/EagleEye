//
//  MissingHouseMemberRow.swift
//  EagleEye
//
//  Stands in for the House member on "Your Reps" when the app can't say who it
//  is. Takes the place of a member row, so the gap is explained rather than
//  just absent.
//

import SwiftUI

struct MissingHouseMemberRow: View {
    let reason: RepresentativesStore.MissingHouseMember
    /// Looks the district up again. Offered only when a lookup is what failed.
    var onRetry: (() async -> Void)?

    @State private var isRetrying = false
    @ScaledMetric(relativeTo: .title2) private var iconSide: CGFloat = 56

    private var title: LocalizedStringKey {
        switch reason {
        case .lookingUp: "Finding your House member…"
        case .districtUnknown: "House district not confirmed"
        case .noMemberListed: "No House member listed"
        }
    }

    private var detail: LocalizedStringKey? {
        switch reason {
        case .lookingUp: nil
        case .districtUnknown: "We couldn't look up your district just now, so your House member isn't shown."
        case .noMemberListed: "Your district's seat may be vacant, or its new member isn't listed yet."
        }
    }

    @ViewBuilder
    private var icon: some View {
        if reason == .lookingUp {
            ProgressView()
        } else {
            Image(systemName: "person.fill.questionmark")
        }
    }

    var body: some View {
        HStack(alignment: reason == .lookingUp ? .center : .top, spacing: 14) {
            icon
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: iconSide, height: iconSide)
                .background(.secondary.opacity(0.12), in: .circle)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    if let detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)

                if reason == .districtUnknown, let onRetry {
                    Button("Try Again") {
                        Task {
                            isRetrying = true
                            await onRetry()
                            isRetrying = false
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isRetrying)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }
}

#Preview {
    VStack {
        MissingHouseMemberRow(reason: .lookingUp)
        MissingHouseMemberRow(reason: .districtUnknown) {}
        MissingHouseMemberRow(reason: .noMemberListed)
    }
    .padding()
}
