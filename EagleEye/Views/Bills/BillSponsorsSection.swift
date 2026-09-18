//
//  BillSponsorsSection.swift
//  EagleEye
//
//  The "Sponsors" section of a bill's detail screen: who introduced it, how
//  many members have signed on and from which parties, whether any of the
//  user's own representatives are among them, and links out to the bill's
//  Congress.gov page and CBO cost estimate.
//

import SwiftUI

struct BillSponsorsSection: View {
    let sponsorship: BillSponsorship

    /// The user's delegation, to call out their own members' involvement.
    @Environment(\.userRepresentatives) private var userRepresentatives
    @State private var showsAllCosponsors = false

    /// The user's members who sponsored or cosponsored this bill.
    private var involvedRepresentatives: [(representative: Representative, role: BillSponsorship.Role)] {
        userRepresentatives.compactMap { representative in
            guard let bioguideID = representative.bioguideID,
                  let role = sponsorship.role(ofBioguideID: bioguideID) else { return nil }
            return (representative, role)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sponsors")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            ForEach(sponsorship.sponsors) { sponsor in
                BackerRow(backer: sponsor, caption: introducedCaption)
            }

            ForEach(involvedRepresentatives, id: \.representative.id) { item in
                Label(
                    item.role == .sponsor
                        ? String(localized: "Your representative \(item.representative.name) introduced this bill.", comment: "Called out on a bill when one of the user's own members of Congress is its sponsor. Placeholder is the member's name.")
                        : String(localized: "Your representative \(item.representative.name) cosponsored this bill.", comment: "Called out on a bill when one of the user's own members of Congress is a cosponsor. Placeholder is the member's name."),
                    systemImage: "person.fill.checkmark"
                )
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.tint)
            }

            if sponsorship.cosponsorCount > 0 {
                cosponsorSummary
            } else {
                Text("No cosponsors yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            links
        }
    }

    private var introducedCaption: String? {
        sponsorship.introducedDate.map {
            String(localized: "Introduced \($0.formatted(.dateTime.month().day().year()))", comment: "Caption under a bill's sponsor. Placeholder is the date the bill was introduced.")
        }
    }

    // MARK: - Cosponsors

    private var cosponsorSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(sponsorship.cosponsorCount) Cosponsors")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
                if sponsorship.isBipartisan {
                    Text("Bipartisan")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.purple)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.purple.opacity(0.15), in: .capsule)
                }
            }

            if !sponsorship.cosponsors.isEmpty {
                PartySplitBar(sponsorship: sponsorship)

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { showsAllCosponsors.toggle() }
                } label: {
                    Label(
                        showsAllCosponsors
                            ? String(localized: "Hide Cosponsors", comment: "Collapses the list of a bill's cosponsors.")
                            : String(localized: "Show All Cosponsors", comment: "Expands the list of a bill's cosponsors."),
                        systemImage: showsAllCosponsors ? "chevron.up" : "chevron.down"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)

                if showsAllCosponsors {
                    VStack(spacing: 10) {
                        ForEach(sponsorship.cosponsors) { cosponsor in
                            BackerRow(backer: cosponsor, caption: nil, isCompact: true)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Links

    @ViewBuilder
    private var links: some View {
        if sponsorship.congressGovURL != nil || sponsorship.costEstimateURL != nil {
            HStack(spacing: 8) {
                if let url = sponsorship.congressGovURL {
                    Link(destination: url) {
                        Label("Full Text", systemImage: "doc.text")
                            .frame(maxWidth: .infinity)
                    }
                    .accessibilityHint("Opens this bill on Congress.gov")
                }
                if let url = sponsorship.costEstimateURL {
                    Link(destination: url) {
                        Label("Cost Estimate", systemImage: "dollarsign.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .accessibilityHint("Opens the Congressional Budget Office's estimate")
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .padding(.top, 2)
        }
    }
}

/// One sponsor or cosponsor, linking to their profile.
private struct BackerRow: View {
    let backer: BillBacker
    let caption: String?
    var isCompact = false

    var body: some View {
        NavigationLink(value: RepresentativeRef(bioguideID: backer.bioguideID)) {
            HStack(spacing: 10) {
                Circle()
                    .fill(backer.party.color)
                    .frame(width: isCompact ? 8 : 10, height: isCompact ? 8 : 10)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(backer.name)
                            .font(isCompact ? .subheadline : .body.weight(.semibold))
                        Text(verbatim: "(\(backer.tag))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let caption {
                        Text(caption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}

/// Cosponsors by party as a stacked bar with a legend.
private struct PartySplitBar: View {
    let sponsorship: BillSponsorship

    private var segments: [(party: Party, count: Int)] {
        [Party.democrat, .independent, .republican]
            .map { ($0, sponsorship.cosponsorCount(of: $0)) }
            .filter { $0.1 > 0 }
    }

    var body: some View {
        let total = max(segments.reduce(0) { $0 + $1.count }, 1)
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(segments, id: \.party) { segment in
                        segment.party.color
                            .frame(width: geo.size.width * CGFloat(segment.count) / CGFloat(total))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            .accessibilityHidden(true)

            HStack(spacing: 14) {
                ForEach(segments, id: \.party) { segment in
                    HStack(spacing: 5) {
                        Circle().fill(segment.party.color).frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(verbatim: "\(segment.count)")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                        Text(LocalizedStringKey(segment.party.rawValue))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
