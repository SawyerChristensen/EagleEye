//
//  CanadaMembersView.swift
//  EagleEye
//
//  A minimal roster of the Canadian House of Commons, following
//  `UKMembersView` / `StateLegislatorsView`'s list conventions
//  (`SectionSubheader`, `RowDivider`, the "nothing loaded" empty state). Unlike
//  the UK roster there is no house picker — `CanadaParliamentService` only
//  exposes the elected Commons. Scaffolding for the Canada expansion (see
//  `docs/InternationalExpansion.md`) — not yet reachable from the main tab bar,
//  since there is no country switcher yet.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Canada section to
/// reach the Commons roster. Carries no payload — the roster is a single
/// national chamber — but gives the section a `Hashable` destination to match
/// how the State Legislature / United Kingdom rows are wired.
struct CanadaMembersDestination: Hashable {}

struct CanadaMembersView: View {
    @State private var store = LegislatureListStore<CanadaMember>()
    private let service = CanadaParliamentService()

    var body: some View {
        Group {
            if store.items.isEmpty && store.isLoading {
                ProgressView("Loading members…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.items.isEmpty {
                noMembersFound
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionSubheader(title: CanadaChamber.commons.displayName)

                        ForEach(store.items.indices, id: \.self) { index in
                            NavigationLink(value: store.items[index]) {
                                CanadaMemberRow(member: store.items[index])
                            }
                            .buttonStyle(.plain)

                            if index < store.items.count - 1 {
                                RowDivider()
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            }
        }
        .navigationTitle("Parliament of Canada")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: CanadaMember.self) { member in
            CanadaMemberDetailView(member: member)
        }
        .task {
            await store.load { try await service.currentMembers() }
        }
    }

    /// Shown when the roster failed to load (the Parliament of Canada data
    /// source was unreachable or returned an error status).
    private var noMembersFound: some View {
        VStack(spacing: 6) {
            Text("No members found")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if let statusMessage = store.statusMessage {
                Text(statusMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 32)
    }
}

/// A single tappable Canadian MP, styled like `UKMemberRow` with an
/// initials-only avatar since portraits aren't wired into this scaffolding yet.
private struct CanadaMemberRow: View {
    let member: CanadaMember

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(member.partyColor.gradient)
                Text(member.initials)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 64, height: 64)

            VStack(alignment: .leading, spacing: 3) {
                Text(member.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(member.constituency ?? member.party)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(member.name), \(member.roleDescription)")
        .accessibilityAddTraits(.isButton)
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
