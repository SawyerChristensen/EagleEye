//
//  StateBillDetailView.swift
//  EagleEye
//
//  Detail screen shown when a bill is tapped in `StateBillsFeedView`.
//  `StateBill` carries far less data than `Bill` (no roll-call votes or
//  sponsors — LegiScan's master list doesn't report either), so this is a
//  minimal screen: title, status, and summary, mirroring
//  `StateLegislatorDetailView`'s simplicity.
//

import SwiftUI

struct StateBillDetailView: View {
    let bill: StateBill

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(bill.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        StateBillStatusBadge(status: bill.status)
                        Text(bill.statusDate, format: .dateTime.month().day().year())
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }

                summarySection

                if let sourceURL = bill.sourceURL {
                    Link(destination: sourceURL) {
                        Label("View Bill Text", systemImage: "arrow.up.right.square")
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            .padding()
            .readableContentWidth()
        }
        .navigationTitle("\(MapBoundary.stateName(for: bill.state)) Bill")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                BillShareLink(
                    title: bill.title,
                    status: bill.status.displayLabel,
                    url: bill.sourceURL
                )
            }
        }
    }

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Summary", systemImage: "text.alignleft")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text(bill.summary)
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
        StateBillDetailView(
            bill: StateBill(
                title: "AB 123 — Sample Act",
                summary: "A sample bill for preview purposes.",
                statusDate: .now,
                status: .passed,
                state: "CA",
                sourceURL: URL(string: "https://legiscan.com")
            )
        )
    }
}
#endif
