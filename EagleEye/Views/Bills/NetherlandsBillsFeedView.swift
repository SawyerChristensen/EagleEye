//
//  NetherlandsBillsFeedView.swift
//  EagleEye
//
//  The Tweede Kamer's recent-legislation feed (OData `Zaak` entities of
//  `Soort` "Wetgeving"). The loading / empty / error / list body and the status
//  capsule live in the shared `LegislatureBillsFeedView`; this file supplies only
//  the Netherlands config, the `recentBills()` call, and the detail builder. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `TweedeKamerService`'s OData endpoint shapes were probed live but a full
//  live-verification pass is a following subtask; the field set is provisional.
//  The API is keyless, so this feed populates for real once the shapes are
//  confirmed — wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Netherlands
/// section to reach the Tweede Kamer legislation feed. Carries no payload — like
/// `NetherlandsMembersDestination` — but keeps the section's wiring symmetrical
/// with the United Kingdom / Canada / Ireland / Australia / Germany / Brazil rows.
struct NetherlandsBillsDestination: Hashable {}

/// The status-capsule content for a `NetherlandsBill`, shared by the feed and
/// `NetherlandsBillDetailView` (via `NetherlandsBillStatusBadge`). The Kamer's
/// status wording (`HuidigeBehandelstatus` / `Status`) is already Dutch, so it is
/// shown verbatim.
private func netherlandsBillStatus(_ bill: NetherlandsBill) -> LegislatureBillStatus {
    LegislatureBillStatus(
        isFinal: bill.concluded,
        finalLabel: "Afgedaan",
        inProgressLabel: bill.handlingStatus ?? bill.status ?? "In behandeling"
    )
}

struct NetherlandsBillsFeedView: View {
    private let service = TweedeKamerService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Tweede Kamer Bills",
                title: { $0.citationTitle ?? $0.title },
                updatedDate: { $0.startedOn },
                originCaption: { "Proposal \($0.designation)" },
                status: netherlandsBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { NetherlandsBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a proposal's status. Kept as a thin wrapper over the
/// shared `LegislatureBillBadge` so `NetherlandsBillDetailView` can render the
/// same capsule outside the feed.
struct NetherlandsBillStatusBadge: View {
    let bill: NetherlandsBill

    var body: some View {
        LegislatureBillBadge(status: netherlandsBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        NetherlandsBillsFeedView()
    }
}
#endif
