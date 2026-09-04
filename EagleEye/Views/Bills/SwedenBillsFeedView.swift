//
//  SwedenBillsFeedView.swift
//  EagleEye
//
//  The Riksdag's recent-legislation feed (open-data `/dokumentlista/` rows
//  filtered to `doktyp=prop` — regeringspropositioner). The loading / empty /
//  error / list body and the status capsule live in the shared
//  `LegislatureBillsFeedView`; this file supplies only the Sweden config, the
//  `recentBills()` call, and the detail builder. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `RiksdagService`'s endpoint field set is modelled from the published
//  docs and a full live-verification pass is a following subtask; the shapes are
//  provisional. The API is keyless, so this feed populates for real once the
//  shapes are confirmed — wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Sweden section
/// to reach the Riksdag legislation feed. Carries no payload — like
/// `SwedenMembersDestination` — but keeps the section's wiring symmetrical with
/// the United Kingdom / Canada / Ireland / Australia / Germany / Brazil /
/// Netherlands rows.
struct SwedenBillsDestination: Hashable {}

/// The status-capsule content for a `SwedenBill`, shared by the feed and
/// `SwedenBillDetailView` (via `SwedenBillStatusBadge`). The Riksdag's status
/// wording (`status`) is already Swedish, so it is shown verbatim; a document is
/// treated as concluded once its status reads "slutbehandlad"/"avslutad".
private func swedenBillStatus(_ bill: SwedenBill) -> LegislatureBillStatus {
    let normalized = (bill.status ?? "").folding(options: .diacriticInsensitive, locale: nil).lowercased()
    let isConcluded = normalized.contains("slutbehandlad") || normalized.contains("avslutad")
    let inProgress = bill.status?.nonEmptyValue
        ?? bill.committee.map { "Hos \($0)" }
        ?? "Under behandling"
    return LegislatureBillStatus(
        isFinal: isConcluded,
        finalLabel: "Slutbehandlad",
        inProgressLabel: inProgress
    )
}

struct SwedenBillsFeedView: View {
    private let service = RiksdagService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Riksdag Bills",
                title: { $0.title },
                updatedDate: { $0.date },
                originCaption: { "Proposal \($0.designation)" },
                status: swedenBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { SwedenBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a document's status. Kept as a thin wrapper over
/// the shared `LegislatureBillBadge` so `SwedenBillDetailView` can render the
/// same capsule outside the feed.
struct SwedenBillStatusBadge: View {
    let bill: SwedenBill

    var body: some View {
        LegislatureBillBadge(status: swedenBillStatus(bill))
    }
}

private extension String {
    var nonEmptyValue: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        SwedenBillsFeedView()
    }
}
#endif
