//
//  UKMembersView.swift
//  EagleEye
//
//  The UK Parliament roster. The picker / loading / error / list body and the
//  member row now live in the shared `LegislatureMembersView`; this file
//  supplies only the UK config, the `currentMembers(house:)` call, and the
//  detail builder. See `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s United Kingdom
/// section to reach the Parliament roster. Carries no payload — the roster is
/// a single national legislature — but gives the section a `Hashable`
/// destination to match how the State Legislature rows are wired.
struct UKMembersDestination: Hashable {}

struct UKMembersView: View {
    private let service = UKParliamentService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<UKMember, UKHouse>(
                navigationTitle: "UK Parliament",
                houses: [("Commons", .commons), ("Lords", .lords)],
                sectionTitle: { ($0 ?? .commons).displayName },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.constituency ?? $0.party },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { house in
                try await service.currentMembers(house: house ?? .commons)
                    .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            },
            detail: { UKMemberDetailView(member: $0) }
        )
    }
}

extension UKMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// A tint for the placeholder avatar, mapped from the handful of UK parties
    /// with a widely recognized color; anything else falls back to gray.
    var partyColor: Color {
        let key = (partyAbbreviation ?? party).lowercased()
        switch key {
        case let k where k.contains("lab"): return .red
        case let k where k.contains("con"): return Color(red: 0.0, green: 0.34, blue: 0.61)
        case let k where k.contains("lib") || k.contains("ld"): return .orange
        case let k where k.contains("snp") || k.contains("scottish national"): return .yellow
        case let k where k.contains("green"): return .green
        case let k where k.contains("dup") || k.contains("democratic unionist"): return .purple
        case let k where k.contains("sf") || k.contains("sinn"): return Color(red: 0.0, green: 0.5, blue: 0.35)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        UKMembersView()
    }
}
#endif
