//
//  NetherlandsBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `NetherlandsBillsFeedView`. The
//  feed rows carry the title, but the matter record is re-fetched on appear via
//  `LegislatureListStore.detail` to fill in the dossier number, submitters, and
//  status the list endpoint may omit; it falls back to the row data it was handed
//  if that fails — otherwise a minimal screen mirroring `BrazilBillDetailView`'s
//  layout: designation, status, title, citation title, parliamentary year,
//  submitters, start date.
//

import SwiftUI

struct NetherlandsBillDetailView: View {
    let bill: NetherlandsBill

    @State private var store = LegislatureListStore<NetherlandsBill>()
    @State private var detailed: NetherlandsBill?
    private let service = TweedeKamerService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: NetherlandsBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        NetherlandsBillStatusBadge(bill: shown)
                        Text(shown.designation)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let started = shown.startedOn {
                            Text(started, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                if let citationTitle = shown.citationTitle, !citationTitle.isEmpty {
                    infoSection(
                        title: "Citation Title",
                        systemImage: "text.quote",
                        value: citationTitle
                    )
                }

                if let handlingStatus = shown.handlingStatus, !handlingStatus.isEmpty {
                    infoSection(
                        title: "Status",
                        systemImage: "flag",
                        value: handlingStatus
                    )
                }

                if let parliamentaryYear = shown.parliamentaryYear, !parliamentaryYear.isEmpty {
                    infoSection(
                        title: "Parliamentary Year",
                        systemImage: "calendar",
                        value: parliamentaryYear
                    )
                }

                if !shown.submitters.isEmpty {
                    infoSection(
                        title: "Submitters",
                        systemImage: "person.2",
                        value: shown.submitters.joined(separator: ", ")
                    )
                }

                if let started = shown.startedOn {
                    infoSection(
                        title: "Started",
                        systemImage: "calendar.badge.clock",
                        value: started.formatted(date: .abbreviated, time: .omitted)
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
                try await service.billDetail(zaakID: bill.zaakID)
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
        NetherlandsBillDetailView(
            bill: NetherlandsBill(
                zaakID: "d1e2f3a4-0000-0000-0000-000000000000",
                number: "2026Z17741",
                title: "Wijziging van de Mededingingswet in verband met de inroepbevoegdheid van de ACM",
                citationTitle: "Wet inroepbevoegdheid ACM",
                status: "Vrijgegeven",
                handlingStatus: "In behandeling",
                parliamentaryYear: "2025-2026",
                dossierNumber: 36774,
                startedOn: .now,
                concluded: false,
                submitters: ["minister van Economische Zaken"]
            )
        )
    }
}
#endif
