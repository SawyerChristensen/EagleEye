//
//  GermanyBillsFeedView.swift
//  EagleEye
//
//  The Bundestag's recent legislation feed (DIP "Gesetzgebung" Vorgänge). The
//  loading / empty / error / list body and the status capsule live in the shared
//  `LegislatureBillsFeedView`; this file supplies only the Germany config, the
//  `recentBills()` call, and the detail builder. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `BundestagParliamentService`'s DIP endpoint shapes are not yet
//  live-verified and `recentBills()` throws `.missingAPIKey` without a
//  configured DIP key, so this feed shows its "Error collecting bill
//  information" state until that follow-up subtask lands. Wired here so the
//  screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Germany section
/// to reach the Bundestag legislation feed. Carries no payload — like
/// `GermanyMembersDestination` — but keeps the section's wiring symmetrical with
/// the United Kingdom / Canada / Ireland / Australia rows.
struct GermanyBillsDestination: Hashable {}

/// The status-capsule content for a `GermanyBill`, shared by the feed and
/// `GermanyBillDetailView` (via `GermanyBillStatusBadge`). DIP's status wording
/// (`beratungsstand`) is already German, so it is shown verbatim.
private func germanyBillStatus(_ bill: GermanyBill) -> LegislatureBillStatus {
    LegislatureBillStatus(
        isFinal: bill.isEnacted,
        finalLabel: "Verkündet",
        inProgressLabel: bill.beratungsstand ?? "In Beratung"
    )
}

struct GermanyBillsFeedView: View {
    private let service = BundestagParliamentService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Bundestag Legislation",
                title: { $0.title },
                updatedDate: { $0.lastUpdated },
                originCaption: { "Initiative: \($0.initiative ?? $0.vorgangstyp ?? "Bundestag")" },
                status: germanyBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { GermanyBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a German legislative process's status. Kept as a
/// thin wrapper over the shared `LegislatureBillBadge` so `GermanyBillDetailView`
/// can render the same capsule outside the feed.
struct GermanyBillStatusBadge: View {
    let bill: GermanyBill

    var body: some View {
        LegislatureBillBadge(status: germanyBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        GermanyBillsFeedView()
    }
}
#endif
