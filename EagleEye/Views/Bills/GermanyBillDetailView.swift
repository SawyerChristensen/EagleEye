//
//  GermanyBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `GermanyBillsFeedView`. The feed
//  rows may already carry the DIP abstract, but the process record is re-fetched
//  on appear via `LegislatureListStore.detail` to fill any gap; it falls back to
//  the row data it was handed if that fails — otherwise a minimal screen
//  mirroring `AustraliaBillDetailView`'s layout: title, status, summary,
//  initiative, subject areas, date.
//

import SwiftUI

struct GermanyBillDetailView: View {
    let bill: GermanyBill

    @State private var store = LegislatureListStore<GermanyBill>()
    @State private var detailed: GermanyBill?
    private let service = BundestagParliamentService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: GermanyBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        GermanyBillStatusBadge(bill: shown)
                        if let updated = shown.lastUpdated {
                            Text(updated, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                summarySection

                if let initiative = shown.initiative, !initiative.isEmpty {
                    infoSection(
                        title: "Initiative",
                        systemImage: "person.3",
                        value: initiative
                    )
                }

                if !shown.sachgebiete.isEmpty {
                    infoSection(
                        title: "Sachgebiete",
                        systemImage: "tag",
                        value: shown.sachgebiete.joined(separator: ", ")
                    )
                }

                if let date = shown.date {
                    infoSection(
                        title: "Datum",
                        systemImage: "calendar",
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
                try await service.billDetail(id: bill.dipID)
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
        GermanyBillDetailView(
            bill: GermanyBill(
                dipID: "296136",
                title: "Gesetz zur Änderung des Klimaschutzgesetzes",
                summary: "Der Entwurf ändert die Sektorziele des Bundes-Klimaschutzgesetzes.",
                beratungsstand: "Überwiesen",
                vorgangstyp: "Gesetzgebung",
                initiative: "Bundesregierung",
                sachgebiete: ["Umwelt", "Energie"],
                wahlperiode: 21,
                isEnacted: false,
                date: .now,
                lastUpdated: .now
            )
        )
    }
}
#endif
