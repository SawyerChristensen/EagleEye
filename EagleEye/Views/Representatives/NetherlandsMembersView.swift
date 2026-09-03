//
//  NetherlandsMembersView.swift
//  EagleEye
//
//  The Tweede Kamer der Staten-Generaal (directly-elected lower house of the
//  Dutch parliament) roster. The loading / error / list body and the member row
//  live in the shared `LegislatureMembersView`; this file supplies only the
//  Netherlands config, the `currentMembers()` call, and the detail builder. Like
//  the Canadian Commons, the Bundestag, and the Câmara there is no house picker —
//  `TweedeKamerService` exposes only the Tweede Kamer (the indirectly-elected
//  Eerste Kamer is deferred to its own subtask). See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `TweedeKamerService`'s OData endpoint shapes were probed live but a full
//  live-verification pass is a following subtask; the field set is provisional.
//  The API is keyless, so this roster populates for real once the shapes are
//  confirmed — wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Netherlands
/// section to reach the Tweede Kamer roster. Carries no payload — the roster is a
/// single national chamber — but gives the section a `Hashable` destination to
/// match how the United Kingdom / Canada / Ireland / Australia / Germany / Brazil
/// rows are wired.
struct NetherlandsMembersDestination: Hashable {}

struct NetherlandsMembersView: View {
    private let service = TweedeKamerService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<NetherlandsMember, Never>(
                navigationTitle: "Tweede Kamer",
                houses: [],
                sectionTitle: { _ in "Tweede Kamer" },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.rowSubtitle },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { _ in try await service.currentMembers() },
            detail: { NetherlandsMemberDetailView(member: $0) }
        )
    }
}

extension NetherlandsMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// The one-line subtitle under the member's name in a roster row: their party
    /// and, when disclosed, place of residence. There is no constituency to show —
    /// all 150 seats are elected nationwide by open-list PR.
    var rowSubtitle: String {
        if let residence, !residence.isEmpty {
            return "\(party) · \(residence)"
        }
        return party
    }

    /// A tint for the placeholder avatar, mapped from the parties currently in the
    /// Tweede Kamer to a widely recognized color; anything else falls back to
    /// gray. The Dutch party system is large and shifts between elections, so this
    /// is a best-effort handful rather than an exhaustive table (mirroring
    /// `BrazilMember.partyColor` / `GermanyMember.partyColor`).
    var partyColor: Color {
        switch party.folding(options: .diacriticInsensitive, locale: nil).uppercased() {
        case "VVD": return Color(red: 0.0, green: 0.29, blue: 0.60)
        case "D66": return Color(red: 0.0, green: 0.60, blue: 0.35)
        case "PVV": return Color(red: 0.0, green: 0.20, blue: 0.50)
        case "GROENLINKS-PVDA", "GL-PVDA", "GROENLINKS", "PVDA": return Color(red: 0.80, green: 0.10, blue: 0.20)
        case "CDA": return Color(red: 0.0, green: 0.50, blue: 0.35)
        case "SP": return Color(red: 0.85, green: 0.05, blue: 0.10)
        case "NSC": return Color(red: 0.0, green: 0.30, blue: 0.55)
        case "CHRISTENUNIE", "CU": return Color(red: 0.0, green: 0.40, blue: 0.75)
        case "VOLT": return Color(red: 0.40, green: 0.20, blue: 0.60)
        case "JA21": return Color(red: 0.05, green: 0.15, blue: 0.40)
        case "SGP": return Color(red: 0.90, green: 0.45, blue: 0.0)
        case "DENK": return Color(red: 0.0, green: 0.60, blue: 0.60)
        case "FVD": return Color(red: 0.50, green: 0.0, blue: 0.13)
        case "BBB": return Color(red: 0.50, green: 0.75, blue: 0.0)
        case "PVDD", "PARTIJ VOOR DE DIEREN": return Color(red: 0.0, green: 0.55, blue: 0.30)
        case "50PLUS": return Color(red: 0.55, green: 0.0, blue: 0.40)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        NetherlandsMembersView()
    }
}
#endif
