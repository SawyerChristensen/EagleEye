//
//  SwedenBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `SwedenBillsFeedView`. The feed
//  rows carry the title, but the document record is re-fetched on appear via
//  `LegislatureListStore.detail` to fill in the subtitle, summary, and status
//  the list endpoint may omit; it falls back to the row data it was handed if
//  that fails — otherwise a minimal screen mirroring `NetherlandsBillDetailView`'s
//  layout: designation, status, title, subtitle, summary, committee,
//  parliamentary year, date.
//

import SwiftUI

struct SwedenBillDetailView: View {
    let bill: SwedenBill

    @State private var store = LegislatureListStore<SwedenBill>()
    @State private var detailed: SwedenBill?
    private let service = RiksdagService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: SwedenBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        SwedenBillStatusBadge(bill: shown)
                        Text(shown.designation)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let date = shown.date {
                            Text(date, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                if let subtitle = shown.subtitle, !subtitle.isEmpty {
                    infoSection(
                        title: "Subtitle",
                        systemImage: "text.quote",
                        value: subtitle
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

                if let parliamentaryYear = shown.parliamentaryYear, !parliamentaryYear.isEmpty {
                    infoSection(
                        title: "Parliamentary Year",
                        systemImage: "calendar",
                        value: parliamentaryYear
                    )
                }

                if let status = shown.status, !status.isEmpty {
                    infoSection(
                        title: "Status",
                        systemImage: "flag",
                        value: status
                    )
                }

                if let date = shown.date {
                    infoSection(
                        title: "Published",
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
                try await service.billDetail(documentID: bill.documentID)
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
        SwedenBillDetailView(
            bill: SwedenBill(
                documentID: "HB03100",
                title: "Budgetpropositionen för 2026",
                subtitle: "Regeringen överlämnar denna proposition till riksdagen",
                summary: "Regeringens förslag till statens budget för 2026.",
                parliamentaryYear: "2025/26",
                number: "100",
                documentType: "Proposition",
                committee: "FiU",
                status: "Hänvisad till utskott",
                documentKind: "prop",
                date: .now
            )
        )
    }
}
#endif
