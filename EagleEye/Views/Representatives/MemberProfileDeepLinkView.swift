//
//  MemberProfileDeepLinkView.swift
//  EagleEye
//
//  Resolves a Bioguide ID from an `eagleeye://representative?bioguide=…` deep
//  link into a full `Representative`, then shows it with `RepresentativeDetailView`.
//  Used when a shared representative link is opened and the member isn't
//  necessarily in the recipient's own delegation — mirrors `MemberBillDetailView`,
//  which does the same for a shared bill link.
//

import SwiftUI

/// A representative addressed only by Bioguide ID — the payload of a
/// `eagleeye://representative` deep link, used as a navigation value so the
/// profile can be pushed before the full member has been resolved.
struct RepresentativeRef: Hashable {
    let bioguideID: String
}

struct MemberProfileDeepLinkView: View {
    let bioguideID: String

    @State private var resolved: Representative?
    @State private var isLoading = true

    /// Fresh directory instances — their on-disk caches are keyed statically, so
    /// a roster warmed by an earlier map visit is read immediately here too.
    private let houseDirectory = NationalHouseDirectory()
    private let senateDirectory = NationalSenateDirectory()

    var body: some View {
        Group {
            if let resolved {
                RepresentativeDetailView(representative: resolved)
            } else if isLoading {
                ProgressView("Loading member…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "Member Unavailable",
                    systemImage: "person.crop.circle.badge.questionmark",
                    description: Text("This member's profile couldn't be loaded.")
                )
            }
        }
        .navigationTitle("Member")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // A profile enriched earlier this session wins outright.
            if let cached = RepresentativeProfileCache.profile(forBioguideID: bioguideID) {
                resolved = cached
                isLoading = false
                return
            }
            // Otherwise fall back to the nationwide rosters (disk cache first,
            // then one network refresh), so the link resolves for any sitting
            // member. `RepresentativeDetailView` fills in the rest on demand.
            await houseDirectory.loadIfNeeded()
            if let match = houseDirectory.members.first(where: { $0.bioguideID == bioguideID }) {
                resolved = match
                isLoading = false
                return
            }
            await senateDirectory.loadIfNeeded()
            resolved = senateDirectory.members.first { $0.bioguideID == bioguideID }
            isLoading = false
        }
    }
}
