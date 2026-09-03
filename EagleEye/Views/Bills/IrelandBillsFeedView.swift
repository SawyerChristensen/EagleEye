//
//  IrelandBillsFeedView.swift
//  EagleEye
//
//  The Oireachtas' recent-bill feed. The loading/empty/error/list body and the
//  status capsule now live in the shared `LegislatureBillsFeedView`; this file
//  supplies only the Ireland config, the `recentBills()` call, and the detail
//  builder. See `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Ireland section to
/// reach the Oireachtas bill feed. Carries no payload — like
/// `IrelandMembersDestination` — but keeps the section's wiring symmetrical with
/// the State Legislature / United Kingdom / Canada rows.
struct IrelandBillsDestination: Hashable {}

/// The status-capsule content for an `IrelandBill`, shared by the feed and
/// `IrelandBillDetailView` (via `IrelandBillStatusBadge`).
private func irelandBillStatus(_ bill: IrelandBill) -> LegislatureBillStatus {
    LegislatureBillStatus(
        isFinal: bill.isEnacted,
        finalLabel: "Enacted",
        inProgressLabel: bill.currentStage ?? bill.status ?? "In progress",
        numberPrefix: "\(bill.number) · "
    )
}

struct IrelandBillsFeedView: View {
    private let service = OireachtasService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Oireachtas Bills",
                title: { $0.title },
                updatedDate: { $0.lastUpdated },
                originCaption: { "Introduced in \($0.originatingHouse.displayName)" },
                status: irelandBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { IrelandBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing an Irish bill's status. Kept as a thin wrapper over
/// the shared `LegislatureBillBadge` so `IrelandBillDetailView` can render the
/// same capsule outside the feed.
struct IrelandBillStatusBadge: View {
    let bill: IrelandBill

    var body: some View {
        LegislatureBillBadge(status: irelandBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        IrelandBillsFeedView()
    }
}
#endif
