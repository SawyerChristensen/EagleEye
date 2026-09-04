//
//  LegislatureBillsFeedView.swift
//  EagleEye
//
//  The shared recent-bill feed for a single national legislature, replacing the
//  byte-for-byte `UKBillsFeedView` / `CanadaBillsFeedView` / `IrelandBillsFeedView`
//  bodies. Each per-country view now supplies only a `LegislatureBillsFeedConfig`
//  (titles + a few closures), the `recentBills()` call as `load`, and a `detail`
//  builder; the loading / error / list plumbing and the status capsule live here
//  once. Mirrors `StateBillsFeedView`'s loading/empty/error conventions. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// The data a bill status capsule needs, computed per-country by
/// `LegislatureBillsFeedConfig.status`. Every country's badge was the same
/// capsule driven by one "has this bill finished its passage" flag plus a
/// couple of labels.
struct LegislatureBillStatus {
    /// The bill has completed its passage (UK `isAct` / Canada
    /// `receivedRoyalAssent` / Ireland `isEnacted`).
    let isFinal: Bool
    /// Capsule text when `isFinal` (e.g. "Act of Parliament", "Royal Assent").
    let finalLabel: String
    /// Capsule text while the bill is still moving
    /// (e.g. `currentStage ?? "In progress"`).
    let inProgressLabel: String
    /// Prepended to the label for legislatures that show a bill number in the
    /// pill ("C-30 · " for Canada / Ireland; `nil` for the UK).
    let numberPrefix: String?

    init(
        isFinal: Bool,
        finalLabel: String,
        inProgressLabel: String,
        numberPrefix: String? = nil
    ) {
        self.isFinal = isFinal
        self.finalLabel = finalLabel
        self.inProgressLabel = inProgressLabel
        self.numberPrefix = numberPrefix
    }
}

/// A colored pill describing a bill's stage, shared by the international bill
/// feeds and their detail screens (via the thin per-country
/// `UK/Canada/IrelandBillStatusBadge` wrappers). Mirrors `StateBillStatusBadge`.
struct LegislatureBillBadge: View {
    let status: LegislatureBillStatus

    @Environment(\.colorScheme) private var colorScheme

    /// A brighter blue in dark mode, where the stock system blue reads too dark
    /// against the near-black feed background.
    private var blue: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.66, blue: 1.0) : .blue
    }

    private var label: String {
        let base = status.isFinal ? status.finalLabel : status.inProgressLabel
        return (status.numberPrefix ?? "") + base
    }

    private var symbolName: String {
        status.isFinal ? "checkmark.seal.fill" : "doc.text"
    }

    private var foregroundColor: Color {
        status.isFinal ? .green : blue
    }

    private var backgroundColor: Color {
        (status.isFinal ? Color.green : blue)
            .opacity(colorScheme == .dark ? 0.18 : 0.1)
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

/// Per-country configuration for `LegislatureBillsFeedView` — everything that
/// varied between the three `*BillsFeedView` files beyond identifiers.
struct LegislatureBillsFeedConfig<Bill> {
    let navigationTitle: LocalizedStringKey
    /// The bill's headline text (`bill.title` for all three today) — genuinely
    /// dynamic, so it stays a plain `String`.
    let title: (Bill) -> String
    /// The date shown on the trailing edge of a feed row, if any
    /// (UK / Ireland `lastUpdated`, Canada `lastEvent`).
    let updatedDate: (Bill) -> Date?
    /// The one-line "Introduced in …" caption under the title. Fixed chrome with
    /// the chamber `displayName` interpolated, so it resolves to a single
    /// translatable unit ("Introduced in %@").
    let originCaption: (Bill) -> LocalizedStringKey
    /// Drives the status capsule.
    let status: (Bill) -> LegislatureBillStatus
}

/// The recent-bill feed for one national legislature: the three-way loading /
/// error / list body that `UK/Canada/IrelandBillsFeedView` each carried
/// verbatim.
struct LegislatureBillsFeedView<Bill: Identifiable & Hashable, Detail: View>: View {
    let config: LegislatureBillsFeedConfig<Bill>
    let load: () async throws -> [Bill]
    @ViewBuilder let detail: (Bill) -> Detail

    @State private var store = LegislatureListStore<Bill>()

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
                        row(for: bill)
                    }
                    // Pin the row separator to the leading edge so it spans the
                    // full width, matching `StateBillsFeedView`.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .listStyle(.plain)
                .refreshable {
                    await runLoad()
                }
            }
        }
        .navigationTitle(config.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Bill.self, destination: detail)
        .task {
            await runLoad()
        }
    }

    private func runLoad() async {
        await store.load { try await load() }
    }

    /// A single feed row: status badge + optional date, the title, and a
    /// one-line origin caption — mirroring the old `*BillRow` layout.
    private func row(for bill: Bill) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                LegislatureBillBadge(status: config.status(bill))
                Spacer(minLength: 8)
                if let updated = config.updatedDate(bill) {
                    Text(updated, format: .dateTime.month().day())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(config.title(bill))
                .font(.headline)

            Text(config.originCaption(bill))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    /// Shown when the feed came back empty, worded per case: a build with no API
    /// key for this legislature's bill source, or a legislature for which no
    /// machine-readable bill source exists at all, each says so and drops the
    /// useless "Try Again" button; a failed request keeps the button and its
    /// detail line. Mirrors `StateBillsFeedView`'s empty state.
    private var errorCollectingBills: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text(emptyTitle)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                if let emptyMessage {
                    Text(emptyMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else if let statusMessage = store.statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if showsRetry {
                Button {
                    Task { await runLoad() }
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

    /// The heading over the empty feed, an error framing only when a request
    /// actually failed.
    private var emptyTitle: LocalizedStringKey {
        switch store.loadFailure {
        case .notConfigured:
            "Live data needs an API key"
        case .sourceUnavailable:
            "No bill feed available"
        case .requestFailed, nil:
            "Error collecting bill information"
        }
    }

    /// A fixed explanatory line for the cases a raw `statusMessage` can't
    /// describe; `nil` falls back to `store.statusMessage` (a `.requestFailed`
    /// detail) or nothing.
    private var emptyMessage: LocalizedStringKey? {
        switch store.loadFailure {
        case .notConfigured:
            "This legislature's bill feed isn't available in this build."
        case .sourceUnavailable:
            "No machine-readable source of bills exists for this legislature."
        case .requestFailed, nil:
            nil
        }
    }

    /// Retrying only helps when a request actually failed or the feed was simply
    /// empty — not when there is no key or no source to reach.
    private var showsRetry: Bool {
        switch store.loadFailure {
        case .notConfigured, .sourceUnavailable: false
        case .requestFailed, nil: true
        }
    }
}
