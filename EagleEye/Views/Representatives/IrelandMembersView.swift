//
//  IrelandMembersView.swift
//  EagleEye
//
//  A minimal roster of the Oireachtas, one house at a time, following
//  `UKMembersView` / `CanadaMembersView`'s list conventions (`SectionSubheader`,
//  `RowDivider`, the "nothing loaded" empty state). The Oireachtas is bicameral,
//  so — like the UK roster — it carries a Dáil / Seanad picker. Scaffolding for
//  the Ireland expansion (see `docs/InternationalExpansion.md`) — not yet
//  reachable from the main tab bar, since there is no country switcher yet.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s Ireland section to
/// reach the Oireachtas roster. Carries no payload — the roster is a single
/// national legislature — but gives the section a `Hashable` destination to
/// match how the State Legislature / United Kingdom / Canada rows are wired.
struct IrelandMembersDestination: Hashable {}

struct IrelandMembersView: View {
    @State private var store = LegislatureListStore<IrelandMember>()
    @State private var house: IrelandHouse = .dail
    private let service = OireachtasService()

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
                        SectionSubheader(title: house.displayName)

                        ForEach(store.items.indices, id: \.self) { index in
                            NavigationLink(value: store.items[index]) {
                                IrelandMemberRow(member: store.items[index])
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
        .safeAreaInset(edge: .top) {
            Picker("House", selection: $house) {
                Text("Dáil").tag(IrelandHouse.dail)
                Text("Seanad").tag(IrelandHouse.seanad)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle("Oireachtas")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: IrelandMember.self) { member in
            IrelandMemberDetailView(member: member)
        }
        .task(id: house) {
            await store.load { try await service.currentMembers(house: house) }
        }
    }

    /// Shown when the roster failed to load (the Oireachtas Open Data API was
    /// unreachable or returned an error status).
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

/// A single tappable member of the Oireachtas, styled like `UKMemberRow` /
/// `CanadaMemberRow` with an initials-only avatar since portraits aren't wired
/// into this scaffolding yet.
private struct IrelandMemberRow: View {
    let member: IrelandMember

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
