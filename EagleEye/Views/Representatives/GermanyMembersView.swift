//
//  GermanyMembersView.swift
//  EagleEye
//
//  The Bundestag (German federal parliament) roster. The loading / error / list
//  body and the member row live in the shared `LegislatureMembersView`; this
//  file supplies only the Germany config, the `currentMembers(wahlperiode:)`
//  call, and the detail builder. Like the Canadian Commons roster there is no
//  house picker — `BundestagParliamentService` exposes only the directly-elected
//  Bundestag (the Bundesrat is a council of state delegates, out of scope). See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `BundestagParliamentService`'s DIP endpoint shapes are live-verified,
//  but `currentMembers(...)` throws `.missingAPIKey` without a configured DIP
//  key, so this roster shows its "No members found" empty state until a key is
//  supplied. Wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Germany section
/// to reach the Bundestag roster. Carries no payload — the roster is a single
/// national chamber — but gives the section a `Hashable` destination to match
/// how the United Kingdom / Canada / Ireland / Australia rows are wired.
struct GermanyMembersDestination: Hashable {}

struct GermanyMembersView: View {
    private let service = BundestagParliamentService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<GermanyMember, Never>(
                navigationTitle: "Bundestag",
                houses: [],
                sectionTitle: { _ in "Bundestag" },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.rowSubtitle },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { _ in try await service.currentMembers() },
            detail: { GermanyMemberDetailView(member: $0) }
        )
    }
}

extension GermanyMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// The one-line subtitle under the member's name in a roster row: their
    /// Bundesland if one is ever populated (DIP's `/person` doesn't provide it
    /// for MdBs today), otherwise their Fraktion.
    var rowSubtitle: String {
        bundesland ?? fraktion
    }

    /// A tint for the placeholder avatar, mapped from the Bundestag Fraktionen
    /// with a widely recognized color; anything else falls back to gray.
    var partyColor: Color {
        let key = fraktion.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        switch key {
        case let k where k.contains("spd"): return .red
        case let k where k.contains("cdu") || k.contains("csu") || k.contains("union"):
            return Color(red: 0.11, green: 0.11, blue: 0.11)
        case let k where k.contains("grun"): return .green
        case let k where k.contains("afd"): return Color(red: 0.0, green: 0.60, blue: 0.85)
        case let k where k.contains("linke"): return Color(red: 0.78, green: 0.06, blue: 0.34)
        case let k where k.contains("fdp") || k.contains("freie demokrat"):
            return Color(red: 1.0, green: 0.80, blue: 0.0)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        GermanyMembersView()
    }
}
#endif
