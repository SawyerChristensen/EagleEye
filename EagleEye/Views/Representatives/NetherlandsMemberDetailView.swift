//
//  NetherlandsMemberDetailView.swift
//  EagleEye
//
//  Profile screen shown when a member is tapped in `NetherlandsMembersView`.
//  `NetherlandsMember` carries far less than `Representative` (no votes,
//  committees, or funders wired in yet), so this is a minimal profile: name,
//  role, party, residence, and person number — mirroring
//  `BrazilMemberDetailView`'s layout conventions.
//

import SwiftUI

struct NetherlandsMemberDetailView: View {
    let member: NetherlandsMember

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

                infoSection(
                    title: "Party",
                    systemImage: "person.3",
                    value: partyValue
                )

                if let residence = member.residence, !residence.isEmpty {
                    infoSection(
                        title: "Residence",
                        systemImage: "mappin.and.ellipse",
                        value: residence
                    )
                }

                if let number = member.personNumber {
                    infoSection(
                        title: "Person Number",
                        systemImage: "number",
                        value: "\(number)"
                    )
                }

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

    /// "VVD — Volkspartij voor Vrijheid en Democratie" when the full party name is
    /// known, otherwise just the abbreviation.
    private var partyValue: String {
        if let partyName = member.partyName, !partyName.isEmpty, partyName != member.party {
            return "\(member.party) — \(partyName)"
        }
        return member.party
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
        NetherlandsMemberDetailView(
            member: NetherlandsMember(
                name: "Inge van Dijk",
                party: "CDA",
                partyName: "Christen-Democratisch Appèl",
                personID: "a1b2c3d4-0000-0000-0000-000000000000",
                personNumber: 4321,
                residence: "Oss",
                gender: "vrouw"
            )
        )
    }
}
#endif
