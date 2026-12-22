//
//  GovernorDetailView.swift
//  EagleEye
//
//  Profile screen shown when a governor is tapped in the Representatives
//  list. Governors carry none of `Representative`'s congressional data (no
//  committees or sponsored bills — see `Governor`), so in place of those
//  sections this shows the notable bills the governor has signed into law,
//  loaded live from `LegiScanService` and cached in `StateLawCache`.
//

import SwiftUI

struct GovernorDetailView: View {
    let governor: Governor

    private let legiScanService = LegiScanService()

    /// Starts filled from `StateLawCache` (if a previous fetch cached this
    /// state) so the section shows instantly on repeat visits, then replaced
    /// once `loadLaws()` returns a fresh list.
    @State private var laws: [StateLaw] = []

    /// Why the last `loadLaws()` produced nothing, so the empty section can say
    /// which of the three it is rather than always claiming "no signed laws".
    /// Only consulted when `laws` is empty — a stale cached list still shows.
    @State private var lawsLoadFailure: LawsLoadFailure?

    /// True while `loadLaws()` runs. With nothing cached that can take a few
    /// seconds (a first visit reads back through the state's sessions), and
    /// the empty section must not claim "No signed laws on record" meanwhile.
    @State private var isLoadingLaws = true

    /// Height of the collapsed Laws Passed list: about two and a half laws
    /// (title, summary, date) before the fade, scaled with Dynamic Type.
    @ScaledMetric(relativeTo: .subheadline) private var collapsedLawsHeight: CGFloat = 300

    private enum LawsLoadFailure {
        /// No LegiScan key in this build — the section's emptiness is about the
        /// build, not the state.
        case notConfigured
        /// The key is present but the request didn't complete.
        case requestFailed
    }

    private var partyColor: Color {
        switch governor.party {
        case .democrat: .blue
        case .republican: .red
        case .independent: .purple
        }
    }

    private var pacFunders: [Funder] { GovernorFunderDirectory.pacFunders(forState: governor.state) }
    private var individualFunders: [Funder] { GovernorFunderDirectory.individualFunders(forState: governor.state) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 14) {
                    GovernorPortrait(governor: governor, size: 120, style: .elevated)
                        .accessibilityHidden(true)

                    VStack(spacing: 6) {
                        Text(governor.name)
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(partyColor)
                                .frame(width: 8, height: 8)
                                .accessibilityHidden(true)
                            Text(governor.roleDescription)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)

                lawsPassedSection
                pacFundersSection
                individualFundersSection
            }
            .padding()
            .readableContentWidth()
        }
        .navigationTitle(governor.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: governor.state) {
            laws = signedByThisGovernor(StateLawCache.cachedLaws(forState: governor.state) ?? [])
            isLoadingLaws = true
            await loadLaws()
            isLoadingLaws = false
        }
    }

    /// Drops laws from before this governor took office. A session can span a
    /// handover, and the ones before it were their predecessor's to sign.
    private func signedByThisGovernor(_ laws: [StateLaw]) -> [StateLaw] {
        guard let tookOffice = governor.tookOffice else { return laws }
        return laws.filter { $0.dateSigned >= tookOffice }
    }

    /// Fetches this governor's state's recently enacted bills from LegiScan
    /// and caches them to disk. Keeps whatever was already showing (cached or
    /// empty) on failure, but records *why* it failed so the empty state can
    /// distinguish a missing key from a failed request from a genuinely empty
    /// legislative record.
    private func loadLaws() async {
        do {
            let fetched = try await legiScanService.signedLaws(forState: governor.state)
            laws = signedByThisGovernor(fetched)
            lawsLoadFailure = nil
            StateLawCache.cacheLaws(fetched, forState: governor.state)
        } catch LegiScanService.ServiceError.missingAPIKey {
            lawsLoadFailure = .notConfigured
        } catch {
            lawsLoadFailure = .requestFailed
        }
    }

    /// The "Laws Passed" section: notable bills this governor has signed,
    /// most recent first. Shown above where contact information will go once
    /// governors carry it.
    private var lawsPassedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Laws Passed", systemImage: "checkmark.seal")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if laws.isEmpty, isLoadingLaws {
                loadingNote
            } else if laws.isEmpty {
                Text(emptyLawsMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if laws.count > Self.lawsShownUncollapsed {
                Collapsible(collapsedHeight: collapsedLawsHeight, accessibilityNoun: "laws passed") {
                    lawRows
                }
            } else {
                lawRows
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .cardBackground()
    }

    /// Up to this many laws show in full; past it the list collapses behind a
    /// fade with a chevron to expand it, like a member's sponsored bills.
    private static let lawsShownUncollapsed = 3

    private var lawRows: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(laws) { law in
                StateLawRow(law: law)
            }
        }
    }

    /// Stands in for the law list while it loads, matching
    /// `RepresentativeDetailView.loadingNote`.
    private var loadingNote: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Loading…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// The line shown in place of the law list when it's empty — a factual
    /// claim about the state only when the data actually loaded.
    private var emptyLawsMessage: LocalizedStringKey {
        switch lawsLoadFailure {
        case .notConfigured:
            "Signed-law data isn't available in this build."
        case .requestFailed:
            "Couldn't load signed laws. Check your connection and try again."
        case nil:
            "No signed laws on record."
        }
    }

    /// Top PAC contributors to this governor's campaign, mirroring
    /// `RepresentativeDetailView`'s equivalent section.
    private var pacFundersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Top PAC Funders", systemImage: "dollarsign.circle")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if pacFunders.isEmpty {
                Text("Funding data unavailable.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(pacFunders, id: \.self) { funder in
                        GovernorFunderRow(funder: funder)
                    }
                    Text("Direct contributions from each organization's political action committee (PAC).")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .cardBackground()
    }

    /// Top individual contributors, grouped by employer or occupation.
    private var individualFundersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Top Individual Funders", systemImage: "person.2")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if individualFunders.isEmpty {
                Text("Individual contributor data unavailable.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(individualFunders, id: \.self) { funder in
                        GovernorFunderRow(funder: funder)
                    }
                    Text("Individual donations totaled by the employer or occupation each contributor reported.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .cardBackground()
    }
}

/// A single funder's name, category, and contribution total.
private struct GovernorFunderRow: View {
    let funder: Funder

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(funder.name)
                    .font(.subheadline)
                if !funder.category.isEmpty {
                    Text(funder.category)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(funder.amount, format: .currency(code: "USD").precision(.fractionLength(0)))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A single signed bill: its title, a short plain-language summary, the date
/// it was signed, and — when known — a link to read more.
private struct StateLawRow: View {
    let law: StateLaw

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(law.title)
                .font(.subheadline.weight(.semibold))
            Text(law.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text(law.dateSigned, format: .dateTime.month().day().year())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                if let url = law.sourceURL {
                    Link("Read more", destination: url)
                        .font(.caption.bold())
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        GovernorDetailView(governor: GovernorDirectory.all[0])
    }
}
