//
//  CanadaBillsFeedView.swift
//  EagleEye
//
//  LEGISinfo's recent-bill feed, following `UKBillsFeedView` /
//  `StateBillsFeedView`'s loading/empty/error conventions but scoped to a
//  single national legislature (no per-state selection) and without the federal
//  feed's pagination/search machinery. Scaffolding for the Canada expansion
//  (see `docs/InternationalExpansion.md`) — not yet reachable from the main tab
//  bar, since there is no country switcher yet.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Canada section to
/// reach the LEGISinfo bill feed. Carries no payload — like
/// `CanadaMembersDestination` — but keeps the section's wiring symmetrical with
/// the State Legislature / United Kingdom rows.
struct CanadaBillsDestination: Hashable {}

struct CanadaBillsFeedView: View {
    @State private var store = LegislatureListStore<CanadaBill>()
    private let service = CanadaParliamentService()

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
                        CanadaBillRow(bill: bill)
                    }
                    // Pin the row separator to the leading edge so it spans
                    // the full width, matching `UKBillsFeedView`.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .listStyle(.plain)
                .refreshable {
                    await load()
                }
            }
        }
        .navigationTitle("Parliament of Canada Bills")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: CanadaBill.self) { bill in
            CanadaBillDetailView(bill: bill)
        }
        .task {
            await load()
        }
    }

    private func load() async {
        await store.load { try await service.recentBills() }
    }

    /// Shown when the feed failed to load (LEGISinfo was unreachable or
    /// returned an error status).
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

/// A single row in the Canadian bill feed: title as the headline, the
/// originating chamber as the description, mirroring `UKBillRow`'s layout.
private struct CanadaBillRow: View {
    let bill: CanadaBill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                CanadaBillStatusBadge(bill: bill)
                Spacer(minLength: 8)
                if let updated = bill.lastEvent {
                    Text(updated, format: .dateTime.month().day())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(bill.title)
                .font(.headline)

            Text("Introduced in the \(bill.originatingChamber.displayName)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A colored pill describing a Canadian bill's status, mirroring
/// `UKBillStatusBadge`'s look. Also used by `CanadaBillDetailView`.
struct CanadaBillStatusBadge: View {
    let bill: CanadaBill

    @Environment(\.colorScheme) private var colorScheme

    /// A brighter blue in dark mode, where the stock system blue reads too
    /// dark against the near-black feed background.
    private var blue: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.66, blue: 1.0) : .blue
    }

    private var label: String {
        bill.receivedRoyalAssent ? "Royal Assent" : (bill.status ?? "In progress")
    }

    private var symbolName: String {
        bill.receivedRoyalAssent ? "checkmark.seal.fill" : "doc.text"
    }

    private var foregroundColor: Color {
        bill.receivedRoyalAssent ? .green : blue
    }

    private var backgroundColor: Color {
        bill.receivedRoyalAssent
            ? .green.opacity(colorScheme == .dark ? 0.18 : 0.1)
            : blue.opacity(colorScheme == .dark ? 0.18 : 0.1)
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName)
                .accessibilityHidden(true)
            Text("\(bill.number) · \(label)")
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
        CanadaBillsFeedView()
    }
}
#endif
