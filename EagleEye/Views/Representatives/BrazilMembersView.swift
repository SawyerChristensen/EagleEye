//
//  BrazilMembersView.swift
//  EagleEye
//
//  The Câmara dos Deputados (lower house of Brazil's Congresso Nacional) roster.
//  The loading / error / list body and the member row live in the shared
//  `LegislatureMembersView`; this file supplies only the Brazil config, the
//  `currentMembers(legislatura:)` call, and the detail builder. Like the
//  Canadian Commons and the Bundestag roster there is no house picker —
//  `BrazilCongressService` exposes only the directly-elected Câmara (the Senado
//  Federal has its own separate API and is deferred). See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `BrazilCongressService`'s Dados Abertos endpoint shapes are modelled
//  from the published Swagger and not yet live-verified (a following subtask
//  does that). The API is keyless, so this roster populates for real once the
//  shapes are confirmed; wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Brazil section
/// to reach the Câmara roster. Carries no payload — the roster is a single
/// national chamber — but gives the section a `Hashable` destination to match
/// how the United Kingdom / Canada / Ireland / Australia / Germany rows are
/// wired.
struct BrazilMembersDestination: Hashable {}

struct BrazilMembersView: View {
    private let service = BrazilCongressService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<BrazilMember, Never>(
                navigationTitle: "Câmara dos Deputados",
                houses: [],
                sectionTitle: { _ in "Câmara dos Deputados" },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.rowSubtitle },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { _ in try await service.currentMembers() },
            detail: { BrazilMemberDetailView(member: $0) }
        )
    }
}

extension BrazilMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// The one-line subtitle under the member's name in a roster row: their
    /// federal unit and party, since deputados are elected statewide (there is
    /// no constituency to show).
    var rowSubtitle: String {
        "\(ufName) (\(party))"
    }

    /// A tint for the placeholder avatar, mapped from the largest Câmara parties
    /// to a widely recognized color; anything else falls back to gray. Brazil's
    /// party system is large and volatile, so this is a best-effort handful
    /// rather than an exhaustive table (mirroring `GermanyMember.partyColor`).
    var partyColor: Color {
        switch party.folding(options: .diacriticInsensitive, locale: nil).uppercased() {
        case "PT": return .red
        case "PL": return Color(red: 0.0, green: 0.20, blue: 0.55)
        case "PSOL": return Color(red: 0.85, green: 0.10, blue: 0.15)
        case "PDT": return Color(red: 0.80, green: 0.10, blue: 0.10)
        case "PSB": return Color(red: 0.90, green: 0.50, blue: 0.0)
        case "MDB": return Color(red: 0.0, green: 0.50, blue: 0.30)
        case "PSDB": return Color(red: 0.0, green: 0.40, blue: 0.75)
        case "PP": return Color(red: 0.0, green: 0.30, blue: 0.70)
        case "REPUBLICANOS": return Color(red: 0.0, green: 0.45, blue: 0.85)
        case "UNIAO", "UNIAO BRASIL": return Color(red: 0.0, green: 0.15, blue: 0.50)
        case "PSD": return Color(red: 0.20, green: 0.45, blue: 0.70)
        case "PCDOB": return Color(red: 0.70, green: 0.05, blue: 0.10)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        BrazilMembersView()
    }
}
#endif
