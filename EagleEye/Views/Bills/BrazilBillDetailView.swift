//
//  BrazilBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `BrazilBillsFeedView`. The feed
//  rows carry the ementa, but the proposal record is re-fetched on appear via
//  `LegislatureListStore.detail` to fill in the detailed ementa, the current
//  procedural situation, and dates the list endpoint omits; it falls back to the
//  row data it was handed if that fails — otherwise a minimal screen mirroring
//  `GermanyBillDetailView`'s layout: designation, status, ementa, situation,
//  last step, presentation date.
//

import SwiftUI

struct BrazilBillDetailView: View {
    let bill: BrazilBill

    @State private var store = LegislatureListStore<BrazilBill>()
    @State private var detailed: BrazilBill?
    private let service = BrazilCongressService()

    /// The richest version of the bill available: the full detail fetch once it
    /// lands, otherwise the feed row we were handed.
    private var shown: BrazilBill { detailed ?? bill }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.summary)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        BrazilBillStatusBadge(bill: shown)
                        Text(shown.designation)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let updated = shown.lastUpdated ?? shown.presentedOn {
                            Text(updated, format: .dateTime.month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                detailedSummarySection

                if let situation = shown.situation, !situation.isEmpty {
                    infoSection(
                        title: "Situation",
                        systemImage: "flag",
                        value: situation
                    )
                }

                if let lastStep = shown.lastStep, !lastStep.isEmpty {
                    infoSection(
                        title: "Latest Step",
                        systemImage: "arrow.triangle.branch",
                        value: lastStep
                    )
                }

                if let presented = shown.presentedOn {
                    infoSection(
                        title: "Presented",
                        systemImage: "calendar",
                        value: presented.formatted(date: .abbreviated, time: .omitted)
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
                    title: shown.summary,
                    status: shown.statusDescription,
                    url: shown.publicURL
                )
            }
        }
        .task {
            if let refreshed = await store.detail({
                try await service.billDetail(id: bill.camaraID)
            }) {
                detailed = refreshed
            }
        }
    }

    @ViewBuilder
    private var detailedSummarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Detailed Summary", systemImage: "text.alignleft")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if let detailedSummary = shown.detailedSummary, !detailedSummary.isEmpty {
                Text(detailedSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if detailed == nil {
                ProgressView()
            } else {
                Text("No further detail is on record for this proposal yet.")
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
        BrazilBillDetailView(
            bill: BrazilBill(
                camaraID: "2390000",
                type: "PL",
                number: 1234,
                year: 2025,
                summary: "Altera a Lei nº 9.503, de 1997 (Código de Trânsito Brasileiro), para dispor sobre sinalização em rodovias.",
                detailedSummary: "Estabelece novas regras de sinalização e fiscalização eletrônica em rodovias federais.",
                situation: "Aguardando Designação de Relator",
                lastStep: "Recebimento pela CCJC",
                presentedOn: .now,
                lastUpdated: .now
            )
        )
    }
}
#endif
