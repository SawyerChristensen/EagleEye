//
//  IrelandMembersView.swift
//  EagleEye
//
//  The Oireachtas roster. The picker / loading / error / list body and the
//  member row now live in the shared `LegislatureMembersView`; this file
//  supplies only the Ireland config, the `currentMembers(house:)` call, and the
//  detail builder. The Oireachtas is bicameral, so — like the UK roster — it
//  carries a Dáil / Seanad picker. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Ireland section to
/// reach the Oireachtas roster. Carries no payload — the roster is a single
/// national legislature — but gives the section a `Hashable` destination to
/// match how the State Legislature / United Kingdom / Canada rows are wired.
struct IrelandMembersDestination: Hashable {}

struct IrelandMembersView: View {
    private let service = OireachtasService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<IrelandMember, IrelandHouse>(
                navigationTitle: "Oireachtas",
                houses: [("Dáil", .dail), ("Seanad", .seanad)],
                sectionTitle: { ($0 ?? .dail).displayName },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.constituency ?? $0.party },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { house in
                try await service.currentMembers(house: house ?? .dail)
            },
            detail: { IrelandMemberDetailView(member: $0) }
        )
    }
}

extension IrelandMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// A tint for the placeholder avatar, mapped from the Irish parties with a
    /// widely recognized color; anything else falls back to gray.
    var partyColor: Color {
        let key = party.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        switch key {
        case let k where k.contains("fianna fail"): return Color(red: 0.0, green: 0.4, blue: 0.3)
        case let k where k.contains("fine gael"): return Color(red: 0.0, green: 0.34, blue: 0.61)
        case let k where k.contains("sinn fein"): return Color(red: 0.0, green: 0.5, blue: 0.35)
        case let k where k.contains("labour"): return .red
        case let k where k.contains("social democrat"): return .purple
        case let k where k.contains("green"): return .green
        case let k where k.contains("people before profit") || k.contains("solidarity"): return .pink
        case let k where k.contains("aontu"): return Color(red: 0.5, green: 0.0, blue: 0.13)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        IrelandMembersView()
    }
}
#endif
