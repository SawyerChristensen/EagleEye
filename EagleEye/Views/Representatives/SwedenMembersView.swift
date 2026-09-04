//
//  SwedenMembersView.swift
//  EagleEye
//
//  The Riksdag (Sweden's unicameral national parliament) roster. The loading /
//  error / list body and the member row live in the shared
//  `LegislatureMembersView`; this file supplies only the Sweden config, the
//  `currentMembers()` call, and the detail builder. Like the Canadian Commons,
//  the Bundestag, the Câmara, and the Tweede Kamer there is no house picker —
//  the Riksdag has been unicameral since 1971. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `RiksdagService`'s open-data endpoint field set is modelled from the
//  published docs and a full live-verification pass is a following subtask; the
//  shapes are provisional. The API is keyless, so this roster populates for real
//  once the shapes are confirmed — wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Sweden section
/// to reach the Riksdag roster. Carries no payload — the roster is a single
/// national chamber — but gives the section a `Hashable` destination to match
/// how the United Kingdom / Canada / Ireland / Australia / Germany / Brazil /
/// Netherlands rows are wired.
struct SwedenMembersDestination: Hashable {}

struct SwedenMembersView: View {
    private let service = RiksdagService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<SwedenMember, Never>(
                navigationTitle: "Riksdag",
                houses: [],
                sectionTitle: { _ in "Riksdag" },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.rowSubtitle },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { _ in try await service.currentMembers() },
            detail: { SwedenMemberDetailView(member: $0) }
        )
    }
}

extension SwedenMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// The one-line subtitle under the member's name in a roster row: their
    /// party and, when disclosed, the multi-member constituency (valkrets) they
    /// were elected in. There is no single-member district — all 349 seats are
    /// filled by party-list PR across the valkretsar.
    var rowSubtitle: String {
        if let constituency, !constituency.isEmpty {
            return "\(party) · \(constituency)"
        }
        return party
    }

    /// A tint for the placeholder avatar, mapped from the eight parties in the
    /// Riksdag to a widely recognized color; anything else falls back to gray
    /// (mirroring `NetherlandsMember.partyColor` / `BrazilMember.partyColor`).
    var partyColor: Color {
        switch party.folding(options: .diacriticInsensitive, locale: nil).uppercased() {
        case "S", "SOCIALDEMOKRATERNA": return Color(red: 0.91, green: 0.07, blue: 0.18)
        case "M", "MODERATERNA": return Color(red: 0.0, green: 0.55, blue: 0.78)
        case "SD", "SVERIGEDEMOKRATERNA": return Color(red: 0.10, green: 0.20, blue: 0.42)
        case "C", "CENTERPARTIET": return Color(red: 0.0, green: 0.60, blue: 0.20)
        case "V", "VANSTERPARTIET": return Color(red: 0.72, green: 0.0, blue: 0.13)
        case "KD", "KRISTDEMOKRATERNA": return Color(red: 0.14, green: 0.12, blue: 0.45)
        case "MP", "MILJOPARTIET": return Color(red: 0.51, green: 0.81, blue: 0.22)
        case "L", "LIBERALERNA", "FP": return Color(red: 0.0, green: 0.42, blue: 0.70)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        SwedenMembersView()
    }
}
#endif
