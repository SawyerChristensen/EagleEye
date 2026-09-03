//
//  CanadaMemberDetailView.swift
//  EagleEye
//
//  Profile screen shown when a member is tapped in `CanadaMembersView`.
//  `CanadaMember` carries far less than `Representative` (no votes, committees,
//  or funders wired in yet), so this is a minimal profile: name, role, riding,
//  province, and party — mirroring `UKMemberDetailView`'s layout conventions.
//

import SwiftUI

struct CanadaMemberDetailView: View {
    let member: CanadaMember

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

                if let constituency = member.constituency, !constituency.isEmpty {
                    infoSection(
                        title: "Riding",
                        systemImage: "map",
                        value: constituency
                    )
                }

                if let province = member.province, !province.isEmpty {
                    infoSection(
                        title: "Province or Territory",
                        systemImage: "mappin.and.ellipse",
                        value: province
                    )
                }

                infoSection(
                    title: "Party",
                    systemImage: "person.3",
                    value: member.party
                )

                if let start = member.membershipStart {
                    infoSection(
                        title: "In the \(member.chamber.displayName) since",
                        systemImage: "calendar",
                        value: start.formatted(date: .abbreviated, time: .omitted)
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
        CanadaMemberDetailView(
            member: CanadaMember(
                name: "Jane Tremblay",
                party: "Liberal",
                chamber: .commons,
                constituency: "Ottawa Centre",
                province: "Ontario",
                membershipStart: .now,
                parliamentID: 1
            )
        )
    }
}
#endif
