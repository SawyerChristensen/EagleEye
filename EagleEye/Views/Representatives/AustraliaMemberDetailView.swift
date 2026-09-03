//
//  AustraliaMemberDetailView.swift
//  EagleEye
//
//  Profile screen shown when a member is tapped in `AustraliaMembersView`.
//  `AustraliaMember` carries far less than `Representative` (no votes,
//  committees, or funders wired in yet), so this is a minimal profile: name,
//  role, electorate / state, party, and chamber — mirroring
//  `IrelandMemberDetailView`'s layout conventions.
//

import SwiftUI

struct AustraliaMemberDetailView: View {
    let member: AustraliaMember

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 12) {
                    ZStack {
                        Circle().fill(member.partyColor.gradient)
                        Text(member.initials)
                            .font(.system(size: 48, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 140, height: 140)
                    .shadow(color: member.partyColor.opacity(0.7), radius: 140 * 0.12)
                    .accessibilityHidden(true)

                    VStack(spacing: 4) {
                        Text(member.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(member.roleDescription)
                            .font(.headline)
                            .foregroundStyle(member.partyColor)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)

                if let electorate = member.electorate, !electorate.isEmpty {
                    infoSection(
                        title: "Electorate",
                        systemImage: "map",
                        value: electorate
                    )
                }

                if let state = member.state, !state.isEmpty {
                    infoSection(
                        title: "State or Territory",
                        systemImage: "mappin.and.ellipse",
                        value: state
                    )
                }

                infoSection(
                    title: "Party",
                    systemImage: "person.3",
                    value: member.party
                )

                infoSection(
                    title: "Chamber",
                    systemImage: "building.columns",
                    value: member.chamber.displayName
                )

                if let profileURL = member.publicProfileURL {
                    officialProfileSection(url: profileURL)
                }
            }
            .padding()
        }
        .navigationTitle(member.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MemberShareLink(
                    name: member.name,
                    summary: member.roleDescription,
                    url: member.publicProfileURL
                )
            }
        }
    }

    private func officialProfileSection(url: URL) -> some View {
        Link(destination: url) {
            VStack(alignment: .leading, spacing: 12) {
                Label("View official profile", systemImage: "arrow.up.right.square")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                Text("Opens in your browser")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isLink)
    }

    private func infoSection(title: LocalizedStringKey, systemImage: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AustraliaMemberDetailView(
            member: AustraliaMember(
                name: "Zali Steggall",
                party: "Independent",
                chamber: .house,
                electorate: "Warringah",
                state: "NSW",
                personID: 10001
            )
        )
    }
}
#endif
