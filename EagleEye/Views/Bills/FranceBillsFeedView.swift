//
//  FranceBillsFeedView.swift
//  EagleEye
//
//  The Assemblée nationale's recent-legislation feed (`nosdeputes.fr`
//  `/{legislature}/dossiers/date/json` rows, most-recently-updated first). The
//  loading / empty / error / list body and the status capsule live in the
//  shared `LegislatureBillsFeedView`; this file supplies only the France
//  config, the `recentBills()` call, and the detail builder. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `nosdeputes.fr` models a dossier as a bundle of sittings, not a bill's
//  legislative stage, so `FranceBill.status` / `.documentType` stay `nil`
//  today (see `AssembleeNationaleService`'s header) — every row reads as "in
//  progress" until a future pass adds a status source.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's France
/// section to reach the Assemblée nationale legislation feed. Carries no
/// payload — like `FranceMembersDestination` — but keeps the section's wiring
/// symmetrical with the United Kingdom / Canada / Ireland / Australia /
/// Germany / Brazil / Netherlands / Sweden / Norway rows.
struct FranceBillsDestination: Hashable {}

/// The status-capsule content for a `FranceBill`, shared by the feed and
/// `FranceBillDetailView` (via `FranceBillStatusBadge`). `nosdeputes.fr`'s
/// dossier endpoints carry no status field, so this treats every dossier as
/// in-progress until the API exposes one (see the note above).
private func franceBillStatus(_ bill: FranceBill) -> LegislatureBillStatus {
    let normalized = (bill.status ?? "").folding(options: .diacriticInsensitive, locale: nil).lowercased()
    let isConcluded = ["adopte", "rejete", "retire", "promulgue"].contains { normalized.contains($0) }
    return LegislatureBillStatus(
        isFinal: isConcluded,
        finalLabel: "Adopté",
        inProgressLabel: bill.status?.nonEmptyOrNil ?? bill.designation
    )
}

struct FranceBillsFeedView: View {
    private let service = AssembleeNationaleService()

    var body: some View {
        LegislatureBillsFeedView(
            config: LegislatureBillsFeedConfig(
                navigationTitle: "Assemblée nationale Bills",
                title: { $0.title },
                updatedDate: { $0.lastUpdated },
                originCaption: { "Reference \($0.designation)" },
                status: franceBillStatus
            ),
            load: { try await service.recentBills() },
            detail: { FranceBillDetailView(bill: $0) }
        )
    }
}

/// A colored pill describing a dossier's status. Kept as a thin wrapper over
/// the shared `LegislatureBillBadge` so `FranceBillDetailView` can render the
/// same capsule outside the feed.
struct FranceBillStatusBadge: View {
    let bill: FranceBill

    var body: some View {
        LegislatureBillBadge(status: franceBillStatus(bill))
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        FranceBillsFeedView()
    }
}
#endif
