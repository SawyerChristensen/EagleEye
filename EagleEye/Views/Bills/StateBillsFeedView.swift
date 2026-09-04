//
//  StateBillsFeedView.swift
//  EagleEye
//
//  A state's current-session bill feed, pushed from the "Your Representatives"
//  tab's State Legislature section (behind Politica+). Mirrors `HomeFeedView`'s
//  loading/empty/error conventions, scoped to one state and without the
//  federal feed's pagination/search/deep-link machinery.
//

import SwiftUI

/// Identifies which state's bill feed to load — the navigation value pushed
/// from `RepresentativesView`'s State Legislature Bills row.
struct StateBillsDestination: Hashable {
    /// Two-letter postal code, matching `Governor.state`.
    let state: String
}

struct StateBillsFeedView: View {
    let state: String

    @State private var store = StateBillsStore()

    var body: some View {
        Group {
            if store.bills.isEmpty && store.isLoading {
                ProgressView("Loading bills…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.bills.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(store.bills) { bill in
                    NavigationLink(value: bill) {
                        StateBillRow(bill: bill)
                    }
                    // Pin the row separator to the leading edge so it spans
                    // the full width, matching `HomeFeedView`.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .listStyle(.plain)
                .refreshable {
                    await store.load(forState: state)
                }
            }
        }
        .navigationTitle("\(MapBoundary.stateName(for: state)) Bills")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: StateBill.self) { bill in
            StateBillDetailView(bill: bill)
        }
        .task(id: state) {
            await store.load(forState: state)
        }
    }

    /// Shown when the feed has no bills, worded to distinguish a build with no
    /// LegiScan key from a failed request from a session that genuinely has no
    /// bills on record — mirroring `GovernorDetailView`'s "Laws Passed" empty
    /// state. The retry button is hidden when retrying cannot help.
    private var emptyState: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text(emptyTitle)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                Text(emptyMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if store.loadFailure != .notConfigured {
                Button {
                    Task { await store.load(forState: state) }
                } label: {
                    Text("Try Again")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: 200)
            }
        }
        .padding(.horizontal, 32)
    }

    /// The heading over the empty state — an error framing only when something
    /// actually went wrong.
    private var emptyTitle: LocalizedStringKey {
        switch store.loadFailure {
        case .notConfigured, .requestFailed:
            "Error collecting bill information"
        case nil:
            "No bills to show"
        }
    }

    /// The line under the heading, saying which of the three empty cases this is.
    private var emptyMessage: LocalizedStringKey {
        switch store.loadFailure {
        case .notConfigured:
            "State bill data isn't available in this build."
        case .requestFailed:
            "Couldn't load bills. Check your connection and try again."
        case nil:
            "No bills are on record for this legislative session yet."
        }
    }
}

/// A single row in the state bill feed: bill name as the title, summary as
/// the description, mirroring `BillRow`'s layout.
private struct StateBillRow: View {
    let bill: StateBill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StateBillStatusBadge(status: bill.status)
                Spacer(minLength: 8)
                Text(bill.statusDate, format: .dateTime.month().day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(bill.title)
                .font(.headline)

            Text(bill.summary.replacingOccurrences(of: "\n", with: " "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A colored pill describing a state bill's LegiScan status, mirroring
/// `StatusBadge`'s look. Also used by `StateBillDetailView`.
struct StateBillStatusBadge: View {
    let status: StateBillStatus

    @Environment(\.colorScheme) private var colorScheme

    /// A brighter blue in dark mode, where the stock system blue reads too
    /// dark against the near-black feed background.
    private var blue: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.66, blue: 1.0) : .blue
    }

    private var foregroundColor: Color {
        switch status.tint {
        case "green": .green
        case "red": .red
        case "blue": blue
        default: .secondary
        }
    }

    private var backgroundColor: Color {
        switch status.tint {
        case "green": .green.opacity(0.1)
        case "red": .red.opacity(colorScheme == .dark ? 0.18 : 0.1)
        case "blue": blue.opacity(colorScheme == .dark ? 0.18 : 0.1)
        // Distinct gray for the fallback; systemGray5 reads too bright in dark
        // mode, so drop to the darker systemGray6 there.
        default: colorScheme == .dark ? Color(.systemGray6) : Color(.systemGray5)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: status.symbolName)
                .accessibilityHidden(true)
            Text(status.displayLabel)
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
        StateBillsFeedView(state: "CA")
    }
}
#endif
