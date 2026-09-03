//
//  CanadaMembersView.swift
//  EagleEye
//
//  The Canadian House of Commons roster. The loading / error / list body and
//  the member row now live in the shared `LegislatureMembersView`; this file
//  supplies only the Canada config, the `currentMembers()` call, and the detail
//  builder. Unlike the UK / Ireland rosters there is no house picker —
//  `CanadaParliamentService` only exposes the elected Commons. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Canada section to
/// reach the Commons roster. Carries no payload — the roster is a single
/// national chamber — but gives the section a `Hashable` destination to match
/// how the State Legislature / United Kingdom rows are wired.
struct CanadaMembersDestination: Hashable {}

struct CanadaMembersView: View {
    private let service = CanadaParliamentService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<CanadaMember, CanadaChamber>(
                navigationTitle: "Parliament of Canada",
                houses: [],
                sectionTitle: { _ in CanadaChamber.commons.displayName },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.constituency ?? $0.party },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { _ in try await service.currentMembers() },
            detail: { CanadaMemberDetailView(member: $0) }
        )
    }
}

extension CanadaMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// A tint for the placeholder avatar, mapped from the federal parties with a
    /// widely recognized color; anything else falls back to gray.
    var partyColor: Color {
        let key = party.lowercased()
        switch key {
        case let k where k.contains("liberal"): return .red
        case let k where k.contains("conservative"): return Color(red: 0.0, green: 0.34, blue: 0.61)
        case let k where k.contains("ndp") || k.contains("new democratic"): return .orange
        case let k where k.contains("bloc"): return Color(red: 0.0, green: 0.66, blue: 0.93)
        case let k where k.contains("green"): return .green
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        CanadaMembersView()
    }
}
#endif
