//
//  BrazilBillsFeedView.swift
//  EagleEye
//
//  The Câmara dos Deputados' recent-legislation feed (Dados Abertos
//  `/proposicoes` of a "bill" type — PL / PLP / PEC / MPV). The loading / empty /
//  error / list body and the status capsule live in the shared
//  `LegislatureBillsFeedView`; this file supplies only the Brazil config, the
//  `recentBills()` call, and the detail builder. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `BrazilCongressService`'s Dados Abertos endpoint shapes are modelled
//  from the published Swagger and not yet live-verified (a following subtask
//  does that). The API is keyless, so this feed populates for real once the
//  shapes are confirmed; wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Brazil section
/// to reach the Câmara legislation feed. Carries no payload — like
/// `BrazilMembersDestination` — but keeps the section's wiring symmetrical with
/// the United Kingdom / Canada / Ireland / Australia / Germany rows.
struct BrazilBillsDestination: Hashable {}

/// The status-capsule content for a `BrazilBill`, shared by the feed and
/// `BrazilBillDetailView` (via `BrazilBillStatusBadge`). The Câmara's status
/// wording (`descricaoSituacao`) is already Portuguese, so it is shown verbatim.
private func brazilBillStatus(_ bill: BrazilBill) -> LegislatureBillStatus {
    LegislatureBillStatus(
        isFinal: bill.isEnacted,
        finalLabel: "Norma Jurídica",
        inProgressLabel: bill.situation ?? "Em tramitação"
    )
}

struct BrazilBillsFeedView: View {
    private let service = BrazilCongressService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Câmara dos Deputados Bills",
                title: { $0.summary },
                updatedDate: { $0.lastUpdated ?? $0.presentedOn },
                originCaption: { "Proposal \($0.designation)" },
                status: brazilBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { BrazilBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a proposal's status. Kept as a thin wrapper over
/// the shared `LegislatureBillBadge` so `BrazilBillDetailView` can render the
/// same capsule outside the feed.
struct BrazilBillStatusBadge: View {
    let bill: BrazilBill

    var body: some View {
        LegislatureBillBadge(status: brazilBillStatus(bill))
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        BrazilBillsFeedView()
    }
}
#endif
