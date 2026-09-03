//
//  UKBillsFeedView.swift
//  EagleEye
//
//  The UK Parliament's recent-bill feed, following `StateBillsFeedView`'s
//  loading/empty/error conventions but scoped to a single national legislature
//  (no per-state selection) and without the federal feed's pagination/search
//  machinery. Scaffolding for the UK expansion (see
//  `docs/InternationalExpansion.md`) — not yet reachable from the main tab bar,
//  since there is no country switcher yet.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s United Kingdom
/// section to reach the Parliament bill feed. Carries no payload — like
/// `UKMembersDestination` — but keeps the section's wiring symmetrical with
/// the State Legislature rows.
struct UKBillsDestination: Hashable {}

struct UKBillsFeedView: View {
    @State private var store = LegislatureListStore<UKBill>()
    private let service = UKParliamentService()

    var body: some View {
        Group {
            if store.items.isEmpty && store.isLoading {
                ProgressView("Loading bills…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.items.isEmpty {
                errorCollectingBills
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(store.items) { bill in
                    NavigationLink(value: bill) {
                        UKBillRow(bill: bill)
                    }
                    // Pin the row separator to the leading edge so it spans
                    // the full width, matching `StateBillsFeedView`.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .listStyle(.plain)
                .refreshable {
                    await load()
                }
            }
        }
        .navigationTitle("UK Parliament Bills")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: UKBill.self) { bill in
            UKBillDetailView(bill: bill)
        }
        .task {
            await load()
        }
    }

    private func load() async {
        await store.load { try await service.recentBills() }
    }

    /// Shown when the feed failed to load (the Parliament API was unreachable
    /// or returned an error status).
    private var errorCollectingBills: some View {
        VStack(spacing: 6) {
            Text("Error collecting bill information")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if let statusMessage = store.statusMessage {
                Text(statusMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 32)
    }
}

/// A single row in the UK bill feed: short title as the headline, the
/// originating house as the description, mirroring `StateBillRow`'s layout.
private struct UKBillRow: View {
    let bill: UKBill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                UKBillStatusBadge(bill: bill)
                Spacer(minLength: 8)
                if let updated = bill.lastUpdated {
                    Text(updated, format: .dateTime.month().day())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(bill.title)
                .font(.headline)

            Text("Started in the \(bill.originatingHouse == .commons ? "House of Commons" : "House of Lords")")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A colored pill describing a UK bill's stage, mirroring
/// `StateBillStatusBadge`'s look. Also used by `UKBillDetailView`.
struct UKBillStatusBadge: View {
    let bill: UKBill

    @Environment(\.colorScheme) private var colorScheme

    /// A brighter blue in dark mode, where the stock system blue reads too
    /// dark against the near-black feed background.
    private var blue: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.66, blue: 1.0) : .blue
    }

    private var label: String {
        bill.isAct ? "Act of Parliament" : (bill.currentStage ?? "In progress")
    }

    private var symbolName: String {
        bill.isAct ? "checkmark.seal.fill" : "doc.text"
    }

    private var foregroundColor: Color {
        bill.isAct ? .green : blue
    }

    private var backgroundColor: Color {
        bill.isAct
            ? .green.opacity(colorScheme == .dark ? 0.18 : 0.1)
            : blue.opacity(colorScheme == .dark ? 0.18 : 0.1)
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName)
                .accessibilityHidden(true)
            Text(label)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(backgroundColor, in: .capsule)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        UKBillsFeedView()
    }
}
#endif
