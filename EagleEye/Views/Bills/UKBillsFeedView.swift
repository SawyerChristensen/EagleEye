//
//  UKBillsFeedView.swift
//  EagleEye
//
//  The UK Parliament's recent-bill feed. The loading/empty/error/list body and
//  the status capsule now live in the shared `LegislatureBillsFeedView`; this
//  file supplies only the UK config, the `recentBills()` call, and the detail
//  builder. See `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s United Kingdom
/// section to reach the Parliament bill feed. Carries no payload — like
/// `UKMembersDestination` — but keeps the section's wiring symmetrical with
/// the State Legislature rows.
struct UKBillsDestination: Hashable {}

/// The status-capsule content for a `UKBill`, shared by the feed and
/// `UKBillDetailView` (via `UKBillStatusBadge`).
private func ukBillStatus(_ bill: UKBill) -> LegislatureBillStatus {
    LegislatureBillStatus(
        isFinal: bill.isAct,
        finalLabel: "Act of Parliament",
        inProgressLabel: bill.currentStage ?? "In progress"
    )
}

struct UKBillsFeedView: View {
    private let service = UKParliamentService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "UK Parliament Bills",
                title: { $0.title },
                updatedDate: { $0.lastUpdated },
                originCaption: {
                    "Started in the \($0.originatingHouse == .commons ? "House of Commons" : "House of Lords")"
                },
                status: ukBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { UKBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a UK bill's stage. Kept as a thin wrapper over the
/// shared `LegislatureBillBadge` so `UKBillDetailView` can render the same
/// capsule outside the feed.
struct UKBillStatusBadge: View {
    let bill: UKBill

    var body: some View {
        LegislatureBillBadge(status: ukBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        UKBillsFeedView()
    }
}
#endif
