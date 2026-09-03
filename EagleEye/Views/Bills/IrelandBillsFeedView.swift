//
//  IrelandBillsFeedView.swift
//  EagleEye
//
//  The Oireachtas' recent-bill feed, following `UKBillsFeedView` /
//  `CanadaBillsFeedView`'s loading/empty/error conventions but scoped to a
//  single national legislature (no per-state selection) and without the federal
//  feed's pagination/search machinery. Scaffolding for the Ireland expansion
//  (see `docs/InternationalExpansion.md`) — not yet reachable from the main tab
//  bar, since there is no country switcher yet.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Ireland section to
/// reach the Oireachtas bill feed. Carries no payload — like
/// `IrelandMembersDestination` — but keeps the section's wiring symmetrical with
/// the State Legislature / United Kingdom / Canada rows.
struct IrelandBillsDestination: Hashable {}

struct IrelandBillsFeedView: View {
    @State private var store = LegislatureListStore<IrelandBill>()
    private let service = OireachtasService()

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
                        IrelandBillRow(bill: bill)
                    }
                    // Pin the row separator to the leading edge so it spans
                    // the full width, matching `CanadaBillsFeedView`.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .listStyle(.plain)
                .refreshable {
                    await load()
                }
            }
        }
        .navigationTitle("Oireachtas Bills")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: IrelandBill.self) { bill in
            IrelandBillDetailView(bill: bill)
        }
        .task {
            await load()
        }
    }

    private func load() async {
        await store.load { try await service.recentBills() }
    }

    /// Shown when the feed failed to load (the Oireachtas Open Data API was
    /// unreachable or returned an error status).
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

/// A single row in the Irish bill feed: title as the headline, the originating
/// house as the description, mirroring `CanadaBillRow`'s layout.
private struct IrelandBillRow: View {
    let bill: IrelandBill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                IrelandBillStatusBadge(bill: bill)
                Spacer(minLength: 8)
                if let updated = bill.lastUpdated {
                    Text(updated, format: .dateTime.month().day())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(bill.title)
                .font(.headline)

            Text("Introduced in \(bill.originatingHouse.displayName)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A colored pill describing an Irish bill's status, mirroring
/// `CanadaBillStatusBadge`'s look. Also used by `IrelandBillDetailView`.
struct IrelandBillStatusBadge: View {
    let bill: IrelandBill

    @Environment(\.colorScheme) private var colorScheme

    /// A brighter blue in dark mode, where the stock system blue reads too
    /// dark against the near-black feed background.
    private var blue: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.66, blue: 1.0) : .blue
    }

    private var label: String {
        bill.isEnacted ? "Enacted" : (bill.currentStage ?? bill.status ?? "In progress")
    }

    private var symbolName: String {
        bill.isEnacted ? "checkmark.seal.fill" : "doc.text"
    }

    private var foregroundColor: Color {
        bill.isEnacted ? .green : blue
    }

    private var backgroundColor: Color {
        bill.isEnacted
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
        IrelandBillsFeedView()
    }
}
#endif
