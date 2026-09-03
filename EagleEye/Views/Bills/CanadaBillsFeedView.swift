//
//  CanadaBillsFeedView.swift
//  EagleEye
//
//  LEGISinfo's recent-bill feed. The loading/empty/error/list body and the
//  status capsule now live in the shared `LegislatureBillsFeedView`; this file
//  supplies only the Canada config, the `recentBills()` call, and the detail
//  builder. See `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Canada section to
/// reach the LEGISinfo bill feed. Carries no payload — like
/// `CanadaMembersDestination` — but keeps the section's wiring symmetrical with
/// the State Legislature / United Kingdom rows.
struct CanadaBillsDestination: Hashable {}

/// The status-capsule content for a `CanadaBill`, shared by the feed and
/// `CanadaBillDetailView` (via `CanadaBillStatusBadge`).
private func canadaBillStatus(_ bill: CanadaBill) -> LegislatureBillStatus {
    LegislatureBillStatus(
        isFinal: bill.receivedRoyalAssent,
        finalLabel: "Royal Assent",
        inProgressLabel: bill.status ?? "In progress",
        numberPrefix: "\(bill.number) · "
    )
}

struct CanadaBillsFeedView: View {
    private let service = CanadaParliamentService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Parliament of Canada Bills",
                title: { $0.title },
                updatedDate: { $0.lastEvent },
                originCaption: { "Introduced in the \($0.originatingChamber.displayName)" },
                status: canadaBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { CanadaBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a Canadian bill's status. Kept as a thin wrapper
/// over the shared `LegislatureBillBadge` so `CanadaBillDetailView` can render
/// the same capsule outside the feed.
struct CanadaBillStatusBadge: View {
    let bill: CanadaBill

    var body: some View {
        LegislatureBillBadge(status: canadaBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        CanadaBillsFeedView()
    }
}
#endif
