//
//  AustraliaBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `AustraliaBillsFeedView`. The
//  feed rows may already carry the long-title summary, but the record can be
//  re-fetched on appear via `LegislatureListStore.detail` to fill any gap; it
//  falls back to the row data it was handed if that fails — otherwise a minimal
//  screen mirroring `IrelandBillDetailView`'s layout: title, status, summary,
//  portfolio, originating chamber.
//

import SwiftUI

struct AustraliaBillDetailView: View {
    let bill: AustraliaBill

    @State private var store = LegislatureListStore<AustraliaBill>()
    @State private var detailed: AustraliaBill?
    private let service = AustraliaParliamentService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: AustraliaBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        AustraliaBillStatusBadge(bill: shown)
                        if let updated = shown.lastUpdated {
                            Text(updated, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                summarySection

                if let portfolio = shown.portfolio, !portfolio.isEmpty {
                    infoSection(
                        title: "Portfolio",
                        systemImage: "briefcase",
                        value: portfolio
                    )
                }

                infoSection(
                    title: "Originating Chamber",
                    systemImage: "building.columns",
                    value: shown.originatingChamber.displayName
                )

                if let introduced = shown.introducedDate {
                    infoSection(
                        title: "Introduced",
                        systemImage: "calendar",
                        value: introduced.formatted(date: .abbreviated, time: .omitted)
                    )
                }
            }
            .padding()
        }
        .navigationTitle("Bill")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                BillShareLink(
                    title: shown.title,
                    status: shown.statusDescription,
                    url: shown.publicURL
                )
            }
        }
        .task {
            if let refreshed = await store.detail({
                try await service.billDetail(registerID: bill.registerID)
            }) {
                detailed = refreshed
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Summary", systemImage: "text.alignleft")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if let summary = shown.summary, !summary.isEmpty {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if detailed == nil {
                ProgressView()
            } else {
                Text("No summary is on record for this bill yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func infoSection(title: LocalizedStringKey, systemImage: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AustraliaBillDetailView(
            bill: AustraliaBill(
                registerID: "C2024B00123",
                title: "Migration Amendment Bill 2024",
                summary: "A Bill for an Act to amend the Migration Act 1958, and for related purposes.",
                originatingChamber: .house,
                portfolio: "Home Affairs",
                currentStage: "Before First Chamber",
                isAssented: false,
                introducedDate: .now,
                lastUpdated: .now
            )
        )
    }
}
#endif
