//
//  UKMembersView.swift
//  EagleEye
//
//  A minimal roster of the UK Parliament, one house at a time, following
//  `StateLegislatorsView`'s list conventions (`SectionSubheader`, `RowDivider`,
//  the "nothing loaded" empty state). Scaffolding for the UK expansion (see
//  `docs/InternationalExpansion.md`) — not yet reachable from the main tab bar,
//  since there is no country switcher yet.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s United Kingdom
/// section to reach the Parliament roster. Carries no payload — the roster is
/// a single national legislature — but gives the section a `Hashable`
/// destination to match how the State Legislature rows are wired.
struct UKMembersDestination: Hashable {}

struct UKMembersView: View {
    @State private var store = LegislatureListStore<UKMember>()
    @State private var house: UKHouse = .commons
    private let service = UKParliamentService()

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
                                UKMemberRow(member: store.items[index])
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
                Text("Commons").tag(UKHouse.commons)
                Text("Lords").tag(UKHouse.lords)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle("UK Parliament")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: UKMember.self) { member in
            UKMemberDetailView(member: member)
        }
        .task(id: house) {
            await store.load {
                try await service.currentMembers(house: house)
                    .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            }
        }
    }

    /// Shown when the roster failed to load (the Parliament API was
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

/// A single tappable UK member, styled like `StateLegislatorRow` with an
/// initials-only avatar since portraits aren't wired into this scaffolding yet.
private struct UKMemberRow: View {
    let member: UKMember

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

extension UKMember {
    /// First initials of the member's name, for the placeholder avatar.
    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// A tint for the placeholder avatar, mapped from the handful of UK parties
    /// with a widely recognized color; anything else falls back to gray.
    var partyColor: Color {
        let key = (partyAbbreviation ?? party).lowercased()
        switch key {
        case let k where k.contains("lab"): return .red
        case let k where k.contains("con"): return Color(red: 0.0, green: 0.34, blue: 0.61)
        case let k where k.contains("lib") || k.contains("ld"): return .orange
        case let k where k.contains("snp") || k.contains("scottish national"): return .yellow
        case let k where k.contains("green"): return .green
        case let k where k.contains("dup") || k.contains("democratic unionist"): return .purple
        case let k where k.contains("sf") || k.contains("sinn"): return Color(red: 0.0, green: 0.5, blue: 0.35)
        default: return .gray
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        UKMembersView()
    }
}
#endif
