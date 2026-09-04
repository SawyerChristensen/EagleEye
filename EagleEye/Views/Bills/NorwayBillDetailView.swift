//
//  NorwayBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a case is tapped in `NorwayBillsFeedView`. The feed
//  rows carry the title, but the case record is re-fetched on appear via
//  `LegislatureListStore.detail` to fill in the short title, summary, and
//  committee the list endpoint may omit; it falls back to the row data it was
//  handed if that fails — otherwise a minimal screen mirroring
//  `SwedenBillDetailView`'s layout: citation, status, title, short title,
//  summary, committee, session, updated date.
//

import SwiftUI

struct NorwayBillDetailView: View {
    let bill: NorwayBill

    @State private var store = LegislatureListStore<NorwayBill>()
    @State private var detailed: NorwayBill?
    private let service = StortingService()

    /// The richest version of the case available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: NorwayBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        NorwayBillStatusBadge(bill: shown)
                        Text(shown.designation)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let date = shown.lastUpdated {
                            Text(date, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                if let shortTitle = shown.shortTitle, !shortTitle.isEmpty {
                    infoSection(
                        title: "Subtitle",
                        systemImage: "text.quote",
                        value: shortTitle
                    )
                }

                if let summary = shown.summary, !summary.isEmpty {
                    infoSection(
                        title: "Summary",
                        systemImage: "doc.text",
                        value: summary
                    )
                }

                if let committee = shown.committee, !committee.isEmpty {
                    infoSection(
                        title: "Committee",
                        systemImage: "building.columns",
                        value: committee
                    )
                }

                if let session = shown.session, !session.isEmpty {
                    infoSection(
                        title: "Session",
                        systemImage: "calendar",
                        value: session
                    )
                }

                if let status = NorwayBill.humanStatus(shown.status) {
                    infoSection(
                        title: "Status",
                        systemImage: "flag",
                        value: status
                    )
                }

                if let date = shown.lastUpdated {
                    infoSection(
                        title: "Updated",
                        systemImage: "calendar.badge.clock",
                        value: date.formatted(date: .abbreviated, time: .omitted)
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
                try await service.billDetail(caseID: bill.caseID)
            }) {
                detailed = refreshed
            }
        }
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
        NorwayBillDetailView(
            bill: NorwayBill(
                caseID: "90123",
                title: "Statsbudsjettet 2026",
                shortTitle: "Statsbudsjettet",
                summary: "Regjeringens forslag til statsbudsjett for 2026.",
                reference: "Prop. 1 S (2025–2026)",
                session: "2025-2026",
                caseType: "budsjett",
                documentGroup: "proposisjon",
                committee: "Finanskomiteen",
                status: "til_behandling",
                lastUpdated: .now
            )
        )
    }
}
#endif
