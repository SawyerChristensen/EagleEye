//
//  FranceMembersView.swift
//  EagleEye
//
//  The Assemblée nationale (France's lower house) roster. The loading / error /
//  list body and the member row live in the shared `LegislatureMembersView`;
//  this file supplies only the France config, the `currentMembers()` call, and
//  the detail builder. Like the Storting, the Riksdag, the Bundestag, and the
//  Tweede Kamer there is no house picker — the Sénat is a deferred upper
//  chamber (see `AssembleeNationaleService`'s header). See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `AssembleeNationaleService.currentMembers()` calls
//  `/deputes/enmandat/json`, which was live-empty as of the 2026-09-04
//  verification — nosdeputes.fr has not yet ingested a roster for the 17th
//  législature. This roster populates for real once that catches up; wired
//  here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's France
/// section to reach the Assemblée nationale roster. Carries no payload — the
/// roster is a single chamber — but gives the section a `Hashable` destination
/// to match how the United Kingdom / Canada / Ireland / Australia / Germany /
/// Brazil / Netherlands / Sweden / Norway rows are wired.
struct FranceMembersDestination: Hashable {}

struct FranceMembersView: View {
    private let service = AssembleeNationaleService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<FranceMember, Never>(
                navigationTitle: "Assemblée nationale",
                houses: [],
                sectionTitle: { _ in "Assemblée nationale" },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.rowSubtitle },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { _ in try await service.currentMembers() },
            detail: { FranceMemberDetailView(member: $0) }
        )
    }
}

extension FranceMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// The one-line subtitle under the member's name in a roster row: their
    /// parliamentary group and, when disclosed, the single-member
    /// circonscription they were elected in.
    var rowSubtitle: String {
        if let constituency, !constituency.isEmpty {
            return "\(party) · \(constituency)"
        }
        return party
    }

    /// A tint for the placeholder avatar, mapped from the parliamentary groups
    /// represented in the Assemblée nationale to a widely recognized color;
    /// anything else falls back to gray (mirroring `NorwayMember.partyColor` /
    /// `SwedenMember.partyColor`).
    var partyColor: Color {
        switch party.folding(options: .diacriticInsensitive, locale: nil).uppercased() {
        case "RE", "RENAISSANCE": return Color(red: 1.0, green: 0.78, blue: 0.0)
        case "RN", "RASSEMBLEMENT NATIONAL": return Color(red: 0.06, green: 0.20, blue: 0.45)
        case "LFI-NFP", "LFI", "LA FRANCE INSOUMISE": return Color(red: 0.72, green: 0.0, blue: 0.20)
        case "LR", "LES REPUBLICAINS": return Color(red: 0.0, green: 0.28, blue: 0.62)
        case "SOC", "SOCIALISTE": return Color(red: 0.92, green: 0.28, blue: 0.55)
        case "DEM", "DEMOCRATE", "MODEM": return Color(red: 0.96, green: 0.55, blue: 0.0)
        case "HOR", "HORIZONS": return Color(red: 0.0, green: 0.55, blue: 0.78)
        case "ECOS", "ECOLOGISTE": return Color(red: 0.30, green: 0.55, blue: 0.16)
        case "GDR", "GAUCHE DEMOCRATE ET REPUBLICAINE": return Color(red: 0.60, green: 0.0, blue: 0.10)
        case "LIOT": return Color(red: 0.36, green: 0.55, blue: 0.55)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        FranceMembersView()
    }
}
#endif
