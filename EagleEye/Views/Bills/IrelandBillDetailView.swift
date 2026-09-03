//
//  IrelandBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `IrelandBillsFeedView`. The feed
//  rows already carry the long-title summary in most cases, but the record can
//  be re-fetched on appear via `LegislatureListStore.detail` to fill any gap;
//  it falls back to the row data it was handed if that fails — otherwise a
//  minimal screen mirroring `CanadaBillDetailView`'s layout: title, status,
//  summary, sponsor, source, originating house.
//

import SwiftUI

struct IrelandBillDetailView: View {
    let bill: IrelandBill

    @State private var store = LegislatureListStore<IrelandBill>()
    @State private var detailed: IrelandBill?
    private let service = OireachtasService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: IrelandBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        IrelandBillStatusBadge(bill: shown)
                        if let updated = shown.lastUpdated {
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

                if let source = shown.source, !source.isEmpty {
                    infoSection(
                        title: "Bill Type",
                        systemImage: "doc.badge.gearshape",
                        value: source
                    )
                }

                infoSection(
                    title: "Originating House",
                    systemImage: "building.columns",
                    value: shown.originatingHouse.displayName
                )
            }
            .padding()
        }
        .navigationTitle("Oireachtas Bill")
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
                try await service.billDetail(year: bill.billYear, number: bill.billNo)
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
        IrelandBillDetailView(
            bill: IrelandBill(
                billNo: "82",
                billYear: "2026",
                title: "Railway Safety Bill 2026",
                summary: "An Act to make further and better provision in relation to the safety of railways.",
                status: "Current",
                currentStage: "Committee Stage",
                sponsor: "Minister for Transport",
                source: "Government",
                originatingHouse: .dail,
                isEnacted: false,
                lastUpdated: .now
            )
        )
    }
}
#endif
