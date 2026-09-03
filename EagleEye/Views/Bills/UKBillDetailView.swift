//
//  UKBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `UKBillsFeedView`. The feed
//  rows carry no summary (`bills-api`'s list endpoint omits the long title),
//  so this screen fetches the full record on appear via
//  `LegislatureListStore.detail` and falls back to the row data it was handed
//  if that fails — otherwise a minimal screen mirroring
//  `StateBillDetailView`'s layout: title, stage, summary, originating house.
//

import SwiftUI

struct UKBillDetailView: View {
    let bill: UKBill

    @State private var store = LegislatureListStore<UKBill>()
    @State private var detailed: UKBill?
    private let service = UKParliamentService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: UKBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        UKBillStatusBadge(bill: shown)
                        if let updated = shown.lastUpdated {
                            Text(updated, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                summarySection

                infoSection(
                    title: "Originating House",
                    systemImage: "building.columns",
                    value: shown.originatingHouse.displayName
                )
            }
            .padding()
        }
        .navigationTitle("UK Parliament Bill")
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
            detailed = await store.detail { try await service.billDetail(id: bill.parliamentID) }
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

    private func infoSection(title: String, systemImage: String, value: String) -> some View {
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
        UKBillDetailView(
            bill: UKBill(
                title: "Renters (Reform) Bill",
                summary: "A bill to make provision changing the law about rented homes.",
                currentStage: "Committee stage",
                originatingHouse: .commons,
                lastUpdated: .now,
                parliamentID: 1
            )
        )
    }
}
#endif
