//
//  RepresentativeDetailView.swift
//  EagleEye
//
//  Profile screen shown when a representative is tapped in the grid. The profile
//  is split into three tabs — About, Votes, and Money — selected with a
//  segmented control below the header. Several sections use placeholder data
//  until the relevant APIs (e.g. a trading-performance source) are wired up.
//

import SwiftUI

struct RepresentativeDetailView: View {
    let representative: Representative

    /// A more complete copy of `representative`, fetched on demand when the
    /// value we were handed is sparse — see `enrichIfNeeded()`. The district
    /// map opens profiles from the nationwide roster, which carries only the
    /// basics (name, party, district) and none of the committee or bill data,
    /// so those are filled in here rather than up front. Nil until (and
    /// unless) that fetch runs.
    @State private var enriched: Representative?

    /// True while the on-demand enrichment fetch is in flight, so the About and
    /// Votes sections can show a spinner instead of an empty note before the
    /// committee, bill, and vote data has arrived. Internal so the per-tab
    /// section builders in the `RepresentativeDetailView+*Tab` extensions can
    /// read it.
    @State var isEnriching = false

    /// The profile actually displayed: the enriched copy once it has loaded,
    /// otherwise the value passed in. Internal for the per-tab extensions.
    var member: Representative { enriched ?? representative }

    /// Why the on-demand contact fetch produced nothing, so the (otherwise
    /// hidden) contact section can say which of the two it is rather than just
    /// disappearing. Only consulted when `member.contact` has nothing to show.
    /// Internal so the `+AboutTab` section builder can read it.
    @State var contactLoadFailure: ContactLoadFailure?

    /// The distinguishable outcomes of loading a member's office contact
    /// details, mirroring `GovernorDetailView.LawsLoadFailure`.
    enum ContactLoadFailure {
        /// No Congress.gov API key is configured in this build.
        case notConfigured
        /// The request reached Congress.gov but failed.
        case requestFailed
    }

    /// The user's bill stances, scored against this member's votes in the
    /// Votes tab's alignment card. Internal for the `+VotesTab` extension.
    @Environment(StancesStore.self) var stancesStore

    private let congressService = CongressService()
    private let committeeService = CommitteeService()
    private let contactService = MemberContactService()
    private let financeService = OpenFECService()

    /// Whether an OpenFEC API key is configured in this build. The Money tab's
    /// funder sections consult it so a missing key reads as "needs a key"
    /// rather than the same "data unavailable" note a failed request gets.
    /// Internal for the `+MoneyTab` section builders.
    var isFinanceConfigured: Bool { financeService.isConfigured }

    /// The three top-level sections of a member's profile.
    private enum ProfileTab: String, CaseIterable, Identifiable {
        case about = "About"
        case votes = "Votes"
        case money = "Money"

        var id: Self { self }

        /// The SF Symbol shown beside the tab's title in the segmented control.
        var systemImage: String {
            switch self {
            case .about: "info.circle"
            case .votes: "checklist"
            case .money: "banknote"
            }
        }
    }

    @State private var selectedTab: ProfileTab = .about

    private var partyColor: Color {
        switch member.party {
        case .democrat: .blue
        case .republican: .red
        case .independent: .purple
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                Picker("Section", selection: $selectedTab) {
                    ForEach(ProfileTab.allCases) { tab in
                        Label(tab.rawValue, systemImage: tab.systemImage).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                switch selectedTab {
                case .about:
                    committeesSection
                    sponsorshipSection
                    contactSection
                case .votes:
                    alignmentSection
                    if !member.keyVotes.isEmpty {
                        VotingRecordSummaryView(summary: VotingRecordSummary(votes: member.keyVotes))
                    }
                    votingHistorySection
                case .money:
                    // "Beats the Market" is temporarily hidden — to be
                    // re-enabled in a later update. Its declaration and
                    // supporting types are kept below.
                    
                    // marketMeterSection
                    pacFundersSection
                    individualFundersSection
                    tradingSection //this previously under market meter section
                }
            }
            .padding()
            .readableContentWidth()
        }
        .navigationTitle(member.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let url = member.deepLinkURL {
                    ShareLink(
                        item: url,
                        subject: Text(member.name),
                        message: Text(member.subtitle)
                    )
                } else {
                    ShareLink(item: "\(member.name)\n\(member.subtitle)")
                }
            }
        }
        .task { await enrichIfNeeded() }
    }

    /// Fills in committee assignments, sponsored/cosponsored bills (and recent
    /// votes), and top PAC/individual funders when the profile was opened with
    /// a sparse member — as it is from the district map, which lists the
    /// nationwide roster. When the profile already carries this data (e.g.
    /// opened from the Representatives tab, where the store pre-enriches the
    /// delegation) or the member has no Bioguide ID to look up (sample data),
    /// this is a no-op. Funders are skipped unless an OpenFEC key is configured.
    private func enrichIfNeeded() async {
        guard enriched == nil,
              let bioguideID = representative.bioguideID,
              representative.committees.isEmpty,
              representative.sponsoredBills.isEmpty,
              representative.cosponsoredBills.isEmpty
        else { return }

        // Reuse a profile enriched earlier this session (e.g. reopening the
        // same member from the map) instead of fetching it all over again.
        if let cached = RepresentativeProfileCache.profile(forBioguideID: bioguideID) {
            enriched = cached
            return
        }

        isEnriching = true
        defer { isEnriching = false }

        // Kick off the profile, committee, and FEC-crosswalk fetches together
        // so they overlap; the per-member funder lookups depend on the
        // crosswalk and run once it resolves.
        async let profile = congressService.enrichedProfile(for: representative)
        async let assignments = committeeService.committeeAssignments()
        async let candidates = financeService.isConfigured
            ? financeService.candidateIDsByBioguide()
            : [:]

        var result = await profile
        if let id = result.bioguideID {
            if let committees = await assignments[id], !committees.isEmpty {
                result = result.withCommittees(committees)
            }
            if let candidateIDs = await candidates[id], !candidateIDs.isEmpty {
                let office = result.office
                async let pac = financeService.topFunders(candidateIDs: candidateIDs, office: office)
                async let individual = financeService.topIndividualFunders(candidateIDs: candidateIDs, office: office)
                let pacFunders = await pac
                let individualFunders = await individual
                if !pacFunders.isEmpty || !individualFunders.isEmpty {
                    result = result.withFunders(pac: pacFunders, individual: individualFunders)
                }
            }
            // The delegation store fetches office contact details up front, but
            // the nationwide roster the district map opens profiles from does
            // not — pull them here, and record why they're absent so the
            // contact section can explain an empty state instead of vanishing.
            do {
                if let contact = try await contactService.officeInfo(forBioguideID: id) {
                    result = result.withContact(ContactInfo(
                        officeAddress: contact.officeAddress,
                        phone: contact.phone,
                        website: contact.website,
                        socialLinks: result.contact?.socialLinks ?? []
                    ))
                }
                contactLoadFailure = nil
            } catch MemberContactService.ServiceError.missingAPIKey {
                contactLoadFailure = .notConfigured
            } catch {
                contactLoadFailure = .requestFailed
            }
        }
        RepresentativeProfileCache.store(result)
        enriched = result
    }

    /// A small inline spinner shown in a section whose data is still being
    /// fetched on demand, standing in for the "nothing on record" note until
    /// the enrichment fetch finishes. Internal for the per-tab extensions.
    var loadingNote: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Loading…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 14) {
            RepresentativePortrait(representative: member, size: 120, style: .elevated)
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(member.name)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                // Party is a dot, not a tint on the whole line: the role reads
                // as text, the dot carries the data.
                HStack(spacing: 6) {
                    Circle()
                        .fill(partyColor)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(member.roleDescription)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Label(member.tenureDescription, systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // The per-tab section builders live in the RepresentativeDetailView+AboutTab,
    // +VotesTab, and +MoneyTab extension files.
}

#if DEBUG
#Preview {
    NavigationStack {
        RepresentativeDetailView(representative: SampleData.representatives[0])
    }
}
#endif
