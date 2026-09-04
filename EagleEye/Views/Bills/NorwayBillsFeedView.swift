//
//  NorwayBillsFeedView.swift
//  EagleEye
//
//  The Storting's recent-legislation feed (open-data `/eksport/saker` rows for
//  the current session, most-recently-updated first). The loading / empty /
//  error / list body and the status capsule live in the shared
//  `LegislatureBillsFeedView`; this file supplies only the Norway config, the
//  `recentBills()` call, and the detail builder. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `StortingService`'s endpoint field set is modelled from the published
//  docs and a full live-verification pass is a following subtask; the shapes are
//  provisional. The API is keyless, so this feed populates for real once the
//  shapes are confirmed — wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Norway section
/// to reach the Storting legislation feed. Carries no payload — like
/// `NorwayMembersDestination` — but keeps the section's wiring symmetrical with
/// the United Kingdom / Canada / Ireland / Australia / Germany / Brazil /
/// Netherlands / Sweden rows.
struct NorwayBillsDestination: Hashable {}

/// The status-capsule content for a `NorwayBill`, shared by the feed and
/// `NorwayBillDetailView` (via `NorwayBillStatusBadge`). The Storting reports
/// `status` as a lowercase token (`til_behandling`), so `NorwayBill.humanStatus`
/// turns it into readable Norwegian; a case is treated as concluded once its
/// status reads `behandlet` / `trukket` / `bortfalt`.
private func norwayBillStatus(_ bill: NorwayBill) -> LegislatureBillStatus {
    let normalized = (bill.status ?? "").folding(options: .diacriticInsensitive, locale: nil).lowercased()
    let isConcluded = ["behandlet", "trukket", "bortfalt"].contains { normalized.contains($0) }
    let inProgress = NorwayBill.humanStatus(bill.status)
        ?? bill.committee.map { "Hos \($0)" }
        ?? "Til behandling"
    return LegislatureBillStatus(
        isFinal: isConcluded,
        finalLabel: "Behandlet",
        inProgressLabel: inProgress
    )
}

struct NorwayBillsFeedView: View {
    private let service = StortingService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Storting Bills",
                title: { $0.title },
                updatedDate: { $0.lastUpdated },
                originCaption: { "Reference \($0.designation)" },
                status: norwayBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { NorwayBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a case's status. Kept as a thin wrapper over the
/// shared `LegislatureBillBadge` so `NorwayBillDetailView` can render the same
/// capsule outside the feed.
struct NorwayBillStatusBadge: View {
    let bill: NorwayBill

    var body: some View {
        LegislatureBillBadge(status: norwayBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        NorwayBillsFeedView()
    }
}
#endif
