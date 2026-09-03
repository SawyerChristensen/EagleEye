//
//  StateLegislatorDetailView.swift
//  EagleEye
//
//  Profile screen shown when a state legislator is tapped in
//  `StateLegislatorsView`. `StateLegislator` carries far less data than
//  `Representative` (no bills, committees, or funders yet — see the state
//  legislature bill feed to-do), so this is a minimal profile: name, role,
//  and district. Mirrors `GovernorDetailView`'s layout conventions.
//

import SwiftUI

struct StateLegislatorDetailView: View {
    let legislator: StateLegislator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 12) {
                    ZStack {
                        Circle().fill(legislator.party.color.gradient)
                        Text(initials)
                            .font(.system(size: 48, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 140, height: 140)
                    .shadow(color: legislator.party.color.opacity(0.7), radius: 140 * 0.12)
                    .accessibilityHidden(true)

                    VStack(spacing: 4) {
                        Text(legislator.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(legislator.roleDescription)
                            .font(.headline)
                            .foregroundStyle(legislator.party.color)
                    }
                }
                .frame(maxWidth: .infinity)

                districtSection

                if let profileURL = legislator.publicProfileURL {
                    officialProfileSection(url: profileURL)
                }
            }
            .padding()
        }
        .navigationTitle(legislator.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MemberShareLink(
                    name: legislator.name,
                    summary: legislator.roleDescription,
                    url: legislator.publicProfileURL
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

    private var initials: String {
        legislator.name
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    private var districtSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("District", systemImage: "map")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text(legislator.district)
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
        StateLegislatorDetailView(
            legislator: StateLegislator(
                name: "Jane Smith",
                party: .democrat,
                chamber: .upper,
                state: "CA",
                district: "SD-011",
                legiscanPeopleID: 1
            )
        )
    }
}
#endif
