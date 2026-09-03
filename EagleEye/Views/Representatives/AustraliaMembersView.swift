//
//  AustraliaMembersView.swift
//  EagleEye
//
//  The Parliament of Australia roster. The picker / loading / error / list body
//  and the member row live in the shared `LegislatureMembersView`; this file
//  supplies only the Australia config, the `currentMembers(chamber:)` call, and
//  the detail builder. The Parliament is bicameral, so — like the UK and
//  Oireachtas rosters — it carries a House / Senate picker. See
//  `docs/InternationalLegislatureSharedComponents.md`.
//
//  NOTE: `AustraliaParliamentService`'s TheyVoteForYou endpoint shapes are not
//  yet live-verified and the member calls throw `.missingAPIKey` without a
//  configured key, so this roster will show its "No members found" empty state
//  until that follow-up subtask lands. Wired here so the screen exists.
//

import SwiftUI

/// The navigation value pushed from the Other Legislatures hub's Australia
/// section to reach the Parliament of Australia roster. Carries no payload — the
/// roster is a single national legislature — but gives the section a `Hashable`
/// destination to match how the United Kingdom / Canada / Ireland rows are
/// wired.
struct AustraliaMembersDestination: Hashable {}

struct AustraliaMembersView: View {
    private let service = AustraliaParliamentService()

    var body: some View {
        LegislatureMembersView(
            config: LegislatureMembersConfig<AustraliaMember, AustraliaChamber>(
                navigationTitle: "Parliament of Australia",
                houses: [("House", .house), ("Senate", .senate)],
                sectionTitle: { ($0 ?? .house).displayName },
                partyColor: { $0.partyColor },
                initials: { $0.initials },
                rowTitle: { $0.name },
                rowSubtitle: { $0.rowSubtitle },
                rowAccessibilityLabel: { "\($0.name), \($0.roleDescription)" }
            ),
            load: { chamber in
                try await service.currentMembers(chamber: chamber ?? .house)
            },
            detail: { AustraliaMemberDetailView(member: $0) }
        )
    }
}

extension AustraliaMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// The one-line subtitle under the member's name in a roster row: their
    /// electorate if they have one (House MPs), otherwise their state (Senators),
    /// otherwise their party.
    var rowSubtitle: String {
        electorate ?? state ?? party
    }

    /// A tint for the placeholder avatar, mapped from the Australian parties with
    /// a widely recognized color; anything else falls back to gray.
    var partyColor: Color {
        let key = party.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        switch key {
        case let k where k.contains("labor"): return .red
        case let k where k.contains("liberal"): return Color(red: 0.0, green: 0.21, blue: 0.51)
        case let k where k.contains("national"): return Color(red: 0.0, green: 0.33, blue: 0.24)
        case let k where k.contains("green"): return .green
        case let k where k.contains("one nation"): return .orange
        case let k where k.contains("lambie"): return Color(red: 0.85, green: 0.44, blue: 0.0)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AustraliaMembersView()
    }
}
#endif
