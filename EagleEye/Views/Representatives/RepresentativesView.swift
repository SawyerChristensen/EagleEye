//
//  RepresentativesView.swift
//  EagleEye
//
//  The left "Your Representatives" tab: the user's congressional delegation.
//

import SwiftUI

struct RepresentativesView: View {
    let representatives: [Representative]
    /// The user's state governor, shown at the bottom of the delegation list.
    var governor: Governor?
    /// True while the delegation is being resolved and there's nothing to show
    /// yet, so the grid shows a spinner instead of a blank screen.
    var isLoading: Bool = false
    /// A user-facing note when the delegation failed to load, shown under
    /// "No representatives found".
    var statusMessage: String? = nil
    /// Why there's no House member among `representatives`, if there isn't.
    var missingHouseMember: RepresentativesStore.MissingHouseMember? = nil
    /// Looks up the delegation for a manually entered ZIP code, offered as a
    /// recovery path when the delegation failed to load.
    var onSubmitZIP: ((String) async -> Void)? = nil
    /// Pull-to-refresh handler for the populated delegation list — a silent
    /// re-resolve of the cached location. Omitted in previews.
    var onRefresh: (() async -> Void)? = nil
    /// Gates the U.S. delegation outside a U.S. region (and the State
    /// Legislature section, parked for 1.1), and is handed to Settings.
    var politicaPlusStore: PoliticaPlusStore
    /// A Bioguide ID from an `eagleeye://representative` share link, pushed onto
    /// this tab's navigation stack. Consumed (set back to `nil`) once pushed, so
    /// re-opening the same link navigates again.
    var deepLinkedRepresentativeID: Binding<String?> = .constant(nil)
    /// The nationwide rosters (shared with the map), for "Find a Member".
    /// `nil` in previews, which hides the search button.
    var mapData: MapDataStore? = nil

    @State private var path = NavigationPath()
    @State private var isSettingsPresented = false
    /// The user's bill stances, for the alignment ring on each member's row.
    @Environment(StancesStore.self) private var stancesStore

    /// The member's "votes your way" score, or `nil` until the user has a
    /// stance on at least one bill that member took a side on — a row with
    /// nothing to score shows no ring at all rather than an empty one.
    private func alignment(for representative: Representative) -> AlignmentScore? {
        guard !stancesStore.records.isEmpty else { return nil }
        let score = AlignmentCalculator.score(for: representative, stances: stancesStore.sortedRecords)
        return score.percent == nil ? nil : score
    }

    private var senators: [Representative] {
        representatives.filter { $0.office == .senator }
    }

    private var houseMembers: [Representative] {
        representatives.filter { $0.office == .representative }
    }

    /// The delegation in display order: the most senior senator first, then
    /// the junior senator, then the House representative.
    private var orderedRepresentatives: [Representative] {
        senators.sorted { $0.tenureStart < $1.tenureStart } + houseMembers
    }

    /// Whether this device's region reads U.S. Congress for free (see
    /// `HomeFeedLegislature.freeForCurrentRegion`, which also covers the
    /// unshipped-region fallback). When false, the whole U.S. delegation /
    /// state tier is gated behind Politica+.
    private var isHomeRegionUS: Bool {
        HomeFeedLegislature.freeForCurrentRegion == .unitedStates
    }

    /// The U.S. delegation: the congressional members, then — once a governor
    /// (and so a state) is known — the governor row. (The state legislature
    /// rows that followed it are parked for 1.1.) Shown open for a U.S.-region
    /// device, wrapped in a single `PoliticaPlusGate` otherwise.
    @ViewBuilder
    private var usDelegationSection: some View {
        if !orderedRepresentatives.isEmpty {
            NavigationLink(value: ScorecardDestination()) {
                ScorecardEntryCard(
                    entries: ScorecardEntry.entries(for: orderedRepresentatives, stances: stancesStore.sortedRecords),
                    stanceCount: stancesStore.records.count
                )
            }
            .buttonStyle(.plain)
            .padding(.bottom, 8)

            SectionSubheader(title: "In Congress")
        }

        ForEach(orderedRepresentatives.indices, id: \.self) { index in
            NavigationLink(value: orderedRepresentatives[index]) {
                RepresentativeRow(
                    representative: orderedRepresentatives[index],
                    alignment: alignment(for: orderedRepresentatives[index])
                )
            }
            .buttonStyle(.plain)

            if index < orderedRepresentatives.count - 1 {
                RowDivider()
            }
        }

        if let missingHouseMember {
            RowDivider()
            MissingHouseMemberRow(reason: missingHouseMember, onRetry: onRefresh)
        }

        if let governor {
            if !orderedRepresentatives.isEmpty {
                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)
            }

            SectionSubheader(title: "In \(governor.capitalCity)")

            NavigationLink(value: governor) {
                GovernorRow(governor: governor)
            }
            .buttonStyle(.plain)

            // Parked for this release (owner, 2026-12-21): the State
            // Legislature section (roster + bill feed) is commented out for
            // 1.1. The feeds work — LegiScan key configured, live-checked —
            // and `StateLegislatorsView`, `StateBillsFeedView` and their
            // `navigationDestination`s in `body` are still built, so
            // uncommenting this block restores the section as it was. The
            // governor's "Laws Passed" (also LegiScan) stays on.
            //
            // RowDivider()
            //     .padding(.top, 4)
            //     .padding(.bottom, 12)
            //
            // SectionSubheader(title: "State Legislature")
            //
            // PoliticaPlusGate(
            //     store: politicaPlusStore,
            //     title: "\(MapBoundary.stateName(for: governor.state)) Legislature",
            //     systemImage: "building.columns.fill"
            // ) {
            //     NavigationLink(value: StateLegislatureDestination(state: governor.state)) {
            //         StateLegislatureRow(stateName: MapBoundary.stateName(for: governor.state))
            //     }
            //     .buttonStyle(.plain)
            // }
            //
            // RowDivider()
            //
            // PoliticaPlusGate(
            //     store: politicaPlusStore,
            //     title: "\(MapBoundary.stateName(for: governor.state)) Legislature Bills",
            //     systemImage: "doc.text.fill"
            // ) {
            //     NavigationLink(value: StateBillsDestination(state: governor.state)) {
            //         StateBillsRow(stateName: MapBoundary.stateName(for: governor.state))
            //     }
            //     .buttonStyle(.plain)
            // }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Group {
                    if representatives.isEmpty && isLoading {
                        ProgressView("Finding your representatives…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if representatives.isEmpty {
                        noRepresentativesFound
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                if isHomeRegionUS {
                                    usDelegationSection
                                } else {
                                    // Outside the U.S., Congress and the
                                    // state tier are just another foreign
                                    // legislature — gate the whole block
                                    // behind Politica+, the way the Other
                                    // Legislatures hub gates every country
                                    // but the user's own.
                                    PoliticaPlusGate(
                                        store: politicaPlusStore,
                                        title: "U.S. Congress",
                                        systemImage: "building.columns.fill"
                                    ) {
                                        VStack(alignment: .leading, spacing: 0) {
                                            usDelegationSection
                                        }
                                    }
                                }

                                // Other legislatures are parked for this
                                // release (owner, 2026-10-20) — see
                                // `otherLegislaturesRow`.
                                // if !orderedRepresentatives.isEmpty || governor != nil {
                                //     RowDivider()
                                //         .padding(.top, 4)
                                //         .padding(.bottom, 12)
                                // }
                                //
                                // otherLegislaturesRow
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 12)
                        }
                        .refreshable {
                            await onRefresh?()
                        }
                    }
                }

                // Parked with the row above.
                // if representatives.isEmpty {
                //     RowDivider()
                //         .padding(.horizontal)
                //
                //     otherLegislaturesRow
                //         .padding(.horizontal, 20)
                // }
            }
            // Short enough to fit a large title in every shipped language;
            // the tab label already says whose they are.
            // Every tab root sets its title the same way: large, in the
            // bar's own row, with the tab's glass buttons on the trailing
            // side, and fixed on scroll (see `tabRootTitle(_:)`).
            .tabRootTitle("Representatives")
            .toolbar {
                // Search first, then Settings at the far right, the same
                // order as Bills' search and Saved Bills, so switching tabs
                // keeps search in place.
                if mapData != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink(value: MemberSearchDestination()) {
                            TabRootIcon("magnifyingglass")
                        }
                        .accessibilityLabel("Find a Member")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        TabRootIcon("gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: MemberSearchDestination.self) { _ in
                if let mapData {
                    PremiumGate(feature: .memberSearch) {
                        MemberSearchView(
                            houseDirectory: mapData.nationalHouseDirectory,
                            senateDirectory: mapData.nationalSenateDirectory
                        )
                    }
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                SettingsView(politicaPlusStore: politicaPlusStore)
            }
            .navigationDestination(for: Representative.self) { rep in
                RepresentativeDetailView(representative: rep)
            }
            .navigationDestination(for: ScorecardDestination.self) { _ in
                PremiumGate(feature: .scorecard) {
                    ScorecardView(representatives: orderedRepresentatives)
                }
            }
            .navigationDestination(for: CompareDestination.self) { destination in
                PremiumGate(feature: .compareMembers) {
                    CompareMembersView(representatives: orderedRepresentatives, leadingKey: destination.leadingKey)
                }
            }
            .navigationDestination(for: Governor.self) { governor in
                GovernorDetailView(governor: governor)
            }
            .navigationDestination(for: LegislationRef.self) { bill in
                MemberBillDetailView(reference: bill)
            }
            .navigationDestination(for: StateLegislatureDestination.self) { destination in
                StateLegislatorsView(state: destination.state)
            }
            .navigationDestination(for: StateBillsDestination.self) { destination in
                StateBillsFeedView(state: destination.state)
            }
            .navigationDestination(for: OtherLegislaturesDestination.self) { _ in
                OtherLegislaturesView(politicaPlusStore: politicaPlusStore)
            }
            .navigationDestination(for: RepresentativeRef.self) { ref in
                MemberProfileDeepLinkView(bioguideID: ref.bioguideID)
            }
        }
        .onChange(of: deepLinkedRepresentativeID.wrappedValue, initial: true) { _, newValue in
            guard let newValue else { return }
            path.append(RepresentativeRef(bioguideID: newValue))
            deepLinkedRepresentativeID.wrappedValue = nil
        }
    }

    /// The single always-visible entry point into the "Other Legislatures" hub
    /// (`OtherLegislaturesView`). Shown independently of the U.S. delegation so
    /// a user outside the U.S. — or one whose delegation failed to load — can
    /// still reach the UK / Canada / Ireland content.
    ///
    /// Parked for this release (owner, 2026-10-20): both places in `body` that
    /// showed it are commented out while the app focuses on the user's own
    /// representatives, governor and map. The hub, its destinations and the
    /// home feed's globe menu are all still built; uncommenting restores them.
    private var otherLegislaturesRow: some View {
        NavigationLink(value: OtherLegislaturesDestination()) {
            OtherLegislaturesRow()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Previous two-per-row grid layout
    //
    // Kept here in case we want to bring the grid back. Superseded by the
    // seniority-ordered list above.
    //
    // private var rows: [[Representative]] {
    //     chunked(senators, by: 2) + chunked(houseMembers, by: 2)
    // }
    //
    // private var gridBody: some View {
    //     ScrollView {
    //         VStack(spacing: 24) {
    //             ForEach(rows.indices, id: \.self) { index in
    //                 HStack(spacing: 0) {
    //                     ForEach(rows[index]) { rep in
    //                         NavigationLink(value: rep) {
    //                             RepresentativeGridCell(representative: rep)
    //                         }
    //                         .buttonStyle(.plain)
    //                         .frame(maxWidth: .infinity)
    //                     }
    //                 }
    //             }
    //         }
    //         .padding(.horizontal, 8)
    //         .padding(.vertical, 12)
    //     }
    // }
    //
    // /// Splits a list into sub-arrays of at most `size` elements.
    // private func chunked(_ reps: [Representative], by size: Int) -> [[Representative]] {
    //     stride(from: 0, to: reps.count, by: size).map {
    //         Array(reps[$0..<min($0 + size, reps.count)])
    //     }
    // }
}

#if DEBUG
#Preview {
    RepresentativesView(
        representatives: SampleData.representatives,
        governor: SampleData.governor,
        politicaPlusStore: PoliticaPlusStore()
    )
    .environment(StancesStore())
}
#endif
