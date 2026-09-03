//
//  CanadaBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `CanadaBillsFeedView`. The feed
//  rows carry no summary (LEGISinfo's list endpoint omits the legislative
//  summary), so this screen fetches the full record on appear via
//  `LegislatureListStore.detail` and falls back to the row data it was handed
//  if that fails — otherwise a minimal screen mirroring `UKBillDetailView`'s
//  layout: title, status, summary, sponsor, originating chamber.
//

import SwiftUI

struct CanadaBillDetailView: View {
    let bill: CanadaBill

    @State private var store = LegislatureListStore<CanadaBill>()
    @State private var detailed: CanadaBill?
    private let service = CanadaParliamentService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: CanadaBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        CanadaBillStatusBadge(bill: shown)
                        if let updated = shown.lastEvent {
                            Text(updated, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                summarySection

                if let sponsor = shown.sponsor, !sponsor.isEmpty {
                    infoSection(
                        title: "Sponsor",
                        systemImage: "person.crop.circle",
                        value: sponsor
                    )
                }

                infoSection(
                    title: "Bill Type",
                    systemImage: "doc.badge.gearshape",
                    value: shown.isGovernmentBill ? "Government bill" : "Private member's bill"
                )

                infoSection(
                    title: "Originating Chamber",
                    systemImage: "building.columns",
                    value: shown.originatingChamber.displayName
                )
            }
            .padding()
        }
        .navigationTitle("Parliament of Canada Bill")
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
            detailed = await store.detail {
                try await service.billDetail(
                    number: bill.number,
                    parliament: bill.parliamentNumber,
                    session: bill.sessionNumber
                )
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
        CanadaBillDetailView(
            bill: CanadaBill(
                number: "C-30",
                title: "An Act to implement certain provisions of the budget",
                summary: "This enactment implements certain income tax measures.",
                status: "At second reading in the House of Commons",
                sponsor: "Hon. Jane Tremblay",
                originatingChamber: .commons,
                isGovernmentBill: true,
                parliamentNumber: 45,
                sessionNumber: 1,
                lastEvent: .now
            )
        )
    }
}
#endif
