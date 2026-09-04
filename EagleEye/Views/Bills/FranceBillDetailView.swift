//
//  FranceBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a dossier is tapped in `FranceBillsFeedView`. The
//  feed rows carry the title, but the dossier is re-fetched on appear via
//  `LegislatureListStore.detail` to fill in the short title, summary, and
//  document type the list endpoint may omit; it falls back to the row data it
//  was handed if that fails — otherwise a minimal screen mirroring
//  `NorwayBillDetailView`'s layout: citation, status, title, short title,
//  summary, législature, updated date.
//

import SwiftUI

struct FranceBillDetailView: View {
    let bill: FranceBill

    @State private var store = LegislatureListStore<FranceBill>()
    @State private var detailed: FranceBill?
    private let service = AssembleeNationaleService()

    /// The richest version of the dossier available: the full detail fetch
    /// once it lands, otherwise the feed row we were handed.
    private var shown: FranceBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        FranceBillStatusBadge(bill: shown)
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

                if let documentType = shown.documentType, !documentType.isEmpty {
                    infoSection(
                        title: "Type",
                        systemImage: "building.columns",
                        value: documentType
                    )
                }

                if let legislature = shown.legislature, !legislature.isEmpty {
                    infoSection(
                        title: "Législature",
                        systemImage: "calendar",
                        value: legislature
                    )
                }

                if let status = shown.status, !status.isEmpty {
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
                try await service.billDetail(slug: bill.dossierID)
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
        FranceBillDetailView(
            bill: FranceBill(
                dossierID: "pjl-finances-2025",
                title: "Projet de loi de finances pour 2025",
                shortTitle: "PLF 2025",
                summary: "Le budget de l'État pour l'année 2025.",
                documentType: "Projet de loi",
                legislature: "16",
                status: nil,
                lastUpdated: .now
            )
        )
    }
}
#endif
