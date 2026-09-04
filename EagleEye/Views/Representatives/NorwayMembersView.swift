//
//  NorwayMembersView.swift
//  EagleEye
//
//  The Storting (Norway's unicameral national parliament) roster. The loading /
//  error / list body and the member row live in the shared
//  `LegislatureMembersView`; this file supplies only the Norway config, the
//  `currentMembers()` call, and the detail builder. Like the Riksdag, the
//  Bundestag, the Câmara, and the Tweede Kamer there is no house picker — the
//  Storting has been formally unicameral since 2009 (the Odelsting/Lagting split
//  was abolished). See `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `StortingService`'s open-data endpoint field set is modelled from the
//  published docs and a full live-verification pass is a following subtask; the
//  shapes are provisional. The API is keyless, so this roster populates for real
//  once the shapes are confirmed — wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Norway section
/// to reach the Storting roster. Carries no payload — the roster is a single
/// national chamber — but gives the section a `Hashable` destination to match
/// how the United Kingdom / Canada / Ireland / Australia / Germany / Brazil /
/// Netherlands / Sweden rows are wired.
struct NorwayMembersDestination: Hashable {}

struct NorwayMembersView: View {
    private let service = StortingService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<NorwayMember, Never>(
                navigationTitle: "Storting",
                houses: [],
                sectionTitle: { _ in "Storting" },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.rowSubtitle },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { _ in try await service.currentMembers() },
            detail: { NorwayMemberDetailView(member: $0) }
        )
    }
}

extension NorwayMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// The one-line subtitle under the member's name in a roster row: their
    /// party and, when disclosed, the multi-member electoral district
    /// (valgdistrikt) they were elected in. There is no single-member seat — all
    /// 169 seats are filled by party-list PR across the valgdistrikter.
    var rowSubtitle: String {
        if let constituency, !constituency.isEmpty {
            return "\(party) · \(constituency)"
        }
        return party
    }

    /// A tint for the placeholder avatar, mapped from the parties represented in
    /// the Storting to a widely recognized color; anything else falls back to
    /// gray (mirroring `SwedenMember.partyColor` / `NetherlandsMember.partyColor`).
    var partyColor: Color {
        switch party.folding(options: .diacriticInsensitive, locale: nil).uppercased() {
        case "A", "AP", "ARBEIDERPARTIET": return Color(red: 0.91, green: 0.07, blue: 0.18)
        case "H", "HOYRE": return Color(red: 0.0, green: 0.55, blue: 0.78)
        case "FRP", "FREMSKRITTSPARTIET": return Color(red: 0.10, green: 0.24, blue: 0.55)
        case "SP", "SENTERPARTIET": return Color(red: 0.0, green: 0.60, blue: 0.32)
        case "SV", "SOSIALISTISK VENSTREPARTI": return Color(red: 0.72, green: 0.0, blue: 0.13)
        case "V", "VENSTRE": return Color(red: 0.0, green: 0.45, blue: 0.36)
        case "KRF", "KRISTELIG FOLKEPARTI": return Color(red: 0.96, green: 0.78, blue: 0.0)
        case "MDG", "MILJOPARTIET DE GRONNE": return Color(red: 0.30, green: 0.55, blue: 0.16)
        case "R", "RODT": return Color(red: 0.60, green: 0.0, blue: 0.10)
        case "PF", "PASIENTFOKUS": return Color(red: 0.36, green: 0.36, blue: 0.36)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        NorwayMembersView()
    }
}
#endif
