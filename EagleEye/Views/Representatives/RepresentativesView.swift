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
    /// Looks up the delegation for a manually entered ZIP code, offered as a
    /// recovery path when the delegation failed to load.
    var onSubmitZIP: ((String) async -> Void)? = nil
    /// Gates the State Legislature section, shown once a governor (and so a
    /// state) is known.
    var politicaPlusStore: PoliticaPlusStore

    @State private var isSettingsPresented = false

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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                RowDivider()
                    .padding(.horizontal)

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
                                if !orderedRepresentatives.isEmpty {
                                    SectionSubheader(title: "In Congress")
                                }

                                ForEach(orderedRepresentatives.indices, id: \.self) { index in
                                    NavigationLink(value: orderedRepresentatives[index]) {
                                        RepresentativeRow(representative: orderedRepresentatives[index])
                                    }
                                    .buttonStyle(.plain)

                                    if index < orderedRepresentatives.count - 1 {
                                        RowDivider()
                                    }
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

                                    RowDivider()
                                        .padding(.top, 4)
                                        .padding(.bottom, 12)

                                    SectionSubheader(title: "State Legislature")

                                    PoliticaPlusGate(
                                        store: politicaPlusStore,
                                        title: "\(MapBoundary.stateName(for: governor.state)) Legislature",
                                        systemImage: "building.columns.fill"
                                    ) {
                                        NavigationLink(value: StateLegislatureDestination(state: governor.state)) {
                                            StateLegislatureRow(stateName: MapBoundary.stateName(for: governor.state))
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    RowDivider()

                                    PoliticaPlusGate(
                                        store: politicaPlusStore,
                                        title: "\(MapBoundary.stateName(for: governor.state)) Legislature Bills",
                                        systemImage: "doc.text.fill"
                                    ) {
                                        NavigationLink(value: StateBillsDestination(state: governor.state)) {
                                            StateBillsRow(stateName: MapBoundary.stateName(for: governor.state))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                if !orderedRepresentatives.isEmpty || governor != nil {
                                    RowDivider()
                                        .padding(.top, 4)
                                        .padding(.bottom, 12)
                                }

                                SectionSubheader(title: "United Kingdom")

                                PoliticaPlusGate(
                                    store: politicaPlusStore,
                                    title: "UK Parliament",
                                    systemImage: "building.columns.fill"
                                ) {
                                    NavigationLink(value: UKMembersDestination()) {
                                        UKMembersRow()
                                    }
                                    .buttonStyle(.plain)
                                }

                                RowDivider()

                                PoliticaPlusGate(
                                    store: politicaPlusStore,
                                    title: "UK Parliament Bills",
                                    systemImage: "doc.text.fill"
                                ) {
                                    NavigationLink(value: UKBillsDestination()) {
                                        UKBillsRow()
                                    }
                                    .buttonStyle(.plain)
                                }

                                RowDivider()
                                    .padding(.top, 4)
                                    .padding(.bottom, 12)

                                SectionSubheader(title: "Canada")

                                PoliticaPlusGate(
                                    store: politicaPlusStore,
                                    title: "Parliament of Canada",
                                    systemImage: "building.columns.fill"
                                ) {
                                    NavigationLink(value: CanadaMembersDestination()) {
                                        CanadaMembersRow()
                                    }
                                    .buttonStyle(.plain)
                                }

                                RowDivider()

                                PoliticaPlusGate(
                                    store: politicaPlusStore,
                                    title: "Parliament of Canada Bills",
                                    systemImage: "doc.text.fill"
                                ) {
                                    NavigationLink(value: CanadaBillsDestination()) {
                                        CanadaBillsRow()
                                    }
                                    .buttonStyle(.plain)
                                }

                                RowDivider()
                                    .padding(.top, 4)
                                    .padding(.bottom, 12)

                                SectionSubheader(title: "Ireland")

                                PoliticaPlusGate(
                                    store: politicaPlusStore,
                                    title: "Oireachtas Éireann",
                                    systemImage: "building.columns.fill"
                                ) {
                                    NavigationLink(value: IrelandMembersDestination()) {
                                        IrelandMembersRow()
                                    }
                                    .buttonStyle(.plain)
                                }

                                RowDivider()

                                PoliticaPlusGate(
                                    store: politicaPlusStore,
                                    title: "Oireachtas Éireann Bills",
                                    systemImage: "doc.text.fill"
                                ) {
                                    NavigationLink(value: IrelandBillsDestination()) {
                                        IrelandBillsRow()
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                        }
                    }
                }
            }
            .navigationTitle("Your Representatives")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                SettingsView(politicaPlusStore: politicaPlusStore)
            }
            .navigationDestination(for: Representative.self) { rep in
                RepresentativeDetailView(representative: rep)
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
            .navigationDestination(for: UKMembersDestination.self) { _ in
                UKMembersView()
            }
            .navigationDestination(for: UKBillsDestination.self) { _ in
                UKBillsFeedView()
            }
            .navigationDestination(for: CanadaMembersDestination.self) { _ in
                CanadaMembersView()
            }
            .navigationDestination(for: CanadaBillsDestination.self) { _ in
                CanadaBillsFeedView()
            }
            .navigationDestination(for: IrelandMembersDestination.self) { _ in
                IrelandMembersView()
            }
            .navigationDestination(for: IrelandBillsDestination.self) { _ in
                IrelandBillsFeedView()
            }
        }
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
}
#endif
