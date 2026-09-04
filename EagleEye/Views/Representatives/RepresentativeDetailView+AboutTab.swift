//
//  RepresentativeDetailView+AboutTab.swift
//  EagleEye
//
//  The About tab's sections — committee assignments, sponsored/cosponsored
//  bills, and contact details. Split out of RepresentativeDetailView.swift
//  with no behavior change.
//

import SwiftUI

extension RepresentativeDetailView {
    // MARK: - About tab

    var committeesSection: some View {
        ProfileSection(title: "Committees", systemImage: "person.3") {
            if member.committees.isEmpty {
                if isEnriching {
                    loadingNote
                } else {
                    EmptyNote("No committee assignments on record.")
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(member.committees, id: \.self) { committee in
                        Text("• \(committee)")
                            .font(.body)
                    }
                }
            }
        }
    }

    var sponsorshipSection: some View {
        ProfileSection(title: "Bills", systemImage: "doc.text") {
            if isEnriching && member.sponsoredBills.isEmpty && member.cosponsoredBills.isEmpty {
                loadingNote
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    BillGroup(title: "Sponsored", bills: member.sponsoredBills)
                    BillGroup(title: "Cosponsored", bills: member.cosponsoredBills)
                }
            }
        }
    }

    /// Office address, phone, website, and social links. Hidden entirely until
    /// contact details have loaded so the profile doesn't show an empty card —
    /// unless the load failed, in which case a one-line note says why rather
    /// than leaving the gap unexplained.
    @ViewBuilder
    var contactSection: some View {
        if let contact = member.contact, contact.hasContent {
            ProfileSection(title: "Contact", systemImage: "envelope") {
                VStack(alignment: .leading, spacing: 12) {
                    if let website = contact.website {
                        ContactRow(
                            systemImage: "globe",
                            text: website.host ?? website.absoluteString,
                            url: website
                        )
                    }
                    if let phone = contact.phone {
                        ContactRow(
                            systemImage: "phone",
                            text: phone,
                            url: Self.telURL(for: phone)
                        )
                    }
                    if let address = contact.officeAddress {
                        ContactRow(systemImage: "building.columns", text: address, url: nil)
                    }
                    if !contact.socialLinks.isEmpty {
                        SocialLinksRow(links: contact.socialLinks)
                            .padding(.top, 2)
                    }
                }
            }
        } else if let failure = contactLoadFailure {
            ProfileSection(title: "Contact", systemImage: "envelope") {
                Text(contactUnavailableMessage(failure))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The note shown in place of the contact section when its load produced
    /// nothing, worded by cause — mirrors `GovernorDetailView.emptyLawsMessage`.
    private func contactUnavailableMessage(
        _ failure: ContactLoadFailure
    ) -> LocalizedStringKey {
        switch failure {
        case .notConfigured:
            "Contact details aren't available in this build."
        case .requestFailed:
            "Couldn't load contact details. Check your connection and try again."
        }
    }

    /// Builds a dialable `tel:` URL from a displayed phone number, keeping only
    /// its digits.
    static func telURL(for phone: String) -> URL? {
        let digits = phone.filter(\.isNumber)
        return digits.isEmpty ? nil : URL(string: "tel:\(digits)")
    }
}
