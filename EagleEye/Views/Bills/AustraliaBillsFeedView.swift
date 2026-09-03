//
//  AustraliaBillsFeedView.swift
//  EagleEye
//
//  The Parliament of Australia's recent-bill feed. The loading / empty / error /
//  list body and the status capsule live in the shared `LegislatureBillsFeedView`;
//  this file supplies only the Australia config, the `recentBills()` call, and
//  the detail builder. See `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: no keyless machine-readable feed of Australian federal
//  bills-in-progress exists (the Federal Register OData API carries only
//  enacted law + instruments, and there is no other free source — see
//  `AustraliaParliamentService`), so `recentBills()` throws
//  `.billsSourceUnavailable` and this feed shows its "Error collecting bill
//  information" state. Wired here so the screen exists for when a source turns
//  up.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Australia
/// section to reach the Parliament of Australia bill feed. Carries no payload —
/// like `AustraliaMembersDestination` — but keeps the section's wiring
/// symmetrical with the United Kingdom / Canada / Ireland rows.
struct AustraliaBillsDestination: Hashable {}

/// The status-capsule content for an `AustraliaBill`, shared by the feed and
/// `AustraliaBillDetailView` (via `AustraliaBillStatusBadge`).
private func australiaBillStatus(_ bill: AustraliaBill) -> LegislatureBillStatus {
    LegislatureBillStatus(
        isFinal: bill.isAssented,
        finalLabel: "Assented",
        inProgressLabel: bill.currentStage ?? "In progress"
    )
}

struct AustraliaBillsFeedView: View {
    private let service = AustraliaParliamentService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Parliament of Australia Bills",
                title: { $0.title },
                updatedDate: { $0.lastUpdated },
                originCaption: { "Introduced in the \($0.originatingChamber.displayName)" },
                status: australiaBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { AustraliaBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing an Australian bill's status. Kept as a thin wrapper
/// over the shared `LegislatureBillBadge` so `AustraliaBillDetailView` can render
/// the same capsule outside the feed.
struct AustraliaBillStatusBadge: View {
    let bill: AustraliaBill

    var body: some View {
        LegislatureBillBadge(status: australiaBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AustraliaBillsFeedView()
    }
}
#endif
