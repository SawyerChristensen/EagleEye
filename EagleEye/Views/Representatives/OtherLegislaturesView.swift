//
//  OtherLegislaturesView.swift
//  EagleEye
//
//  The "Other Legislatures" hub reached from a single always-visible row on the
//  "Your Representatives" tab. Collects the national-legislature entry points
//  (United Kingdom, Canada, Ireland, Australia, Germany, Brazil, Netherlands, Sweden, Norway, France) that used to be hard-coded onto the bottom
//  of the delegation list — where a user with no U.S. delegation could never
//  reach them. Each country is a `SectionSubheader` plus its Members / Bills
//  rows, wrapped in `PoliticaPlusGate` and still pushing the same
//  `*Destination` navigation values — except the legislature this device's
//  region reads for free (see `HomeFeedLegislature.freeForCurrentRegion`),
//  whose rows are shown ungated.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s single "Other
/// Legislatures" row. Carries no payload — the hub lists every available
/// country itself.
struct OtherLegislaturesDestination: Hashable {}

struct OtherLegislaturesView: View {
    /// Gates every country's rows behind the Politica+ entitlement — except
    /// the one matching `freeLegislature`.
    var politicaPlusStore: PoliticaPlusStore

    /// The national legislature this device's region reads for free (see
    /// `HomeFeedLegislature.freeForCurrentRegion`). Its block in the hub is
    /// shown ungated; every other country stays behind Politica+, mirroring
    /// the Home feed's region-based split.
    private var freeLegislature: HomeFeedLegislature { .freeForCurrentRegion }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                countrySection(
                    title: "United Kingdom",
                    legislature: .unitedKingdom,
                    membersTitle: "UK Parliament",
                    billsTitle: "UK Parliament Bills",
                    members: {
                        NavigationLink(value: UKMembersDestination()) {
                            UKMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: UKBillsDestination()) {
                            UKBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Canada",
                    legislature: .canada,
                    membersTitle: "Parliament of Canada",
                    billsTitle: "Parliament of Canada Bills",
                    members: {
                        NavigationLink(value: CanadaMembersDestination()) {
                            CanadaMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: CanadaBillsDestination()) {
                            CanadaBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Ireland",
                    legislature: .ireland,
                    membersTitle: "Oireachtas Éireann",
                    billsTitle: "Oireachtas Éireann Bills",
                    members: {
                        NavigationLink(value: IrelandMembersDestination()) {
                            IrelandMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: IrelandBillsDestination()) {
                            IrelandBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Australia",
                    legislature: .australia,
                    membersTitle: "Parliament of Australia",
                    billsTitle: "Parliament of Australia Bills",
                    members: {
                        NavigationLink(value: AustraliaMembersDestination()) {
                            AustraliaMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: AustraliaBillsDestination()) {
                            AustraliaBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Germany",
                    legislature: .germany,
                    membersTitle: "Deutscher Bundestag",
                    billsTitle: "Deutscher Bundestag Bills",
                    members: {
                        NavigationLink(value: GermanyMembersDestination()) {
                            GermanyMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: GermanyBillsDestination()) {
                            GermanyBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Brazil",
                    legislature: .brazil,
                    membersTitle: "Câmara dos Deputados",
                    billsTitle: "Câmara dos Deputados Bills",
                    members: {
                        NavigationLink(value: BrazilMembersDestination()) {
                            BrazilMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: BrazilBillsDestination()) {
                            BrazilBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Netherlands",
                    legislature: .netherlands,
                    membersTitle: "Tweede Kamer",
                    billsTitle: "Tweede Kamer Bills",
                    members: {
                        NavigationLink(value: NetherlandsMembersDestination()) {
                            NetherlandsMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: NetherlandsBillsDestination()) {
                            NetherlandsBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Sweden",
                    legislature: .sweden,
                    membersTitle: "Riksdag",
                    billsTitle: "Riksdag Bills",
                    members: {
                        NavigationLink(value: SwedenMembersDestination()) {
                            SwedenMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: SwedenBillsDestination()) {
                            SwedenBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "Norway",
                    legislature: .norway,
                    membersTitle: "Storting",
                    billsTitle: "Storting Bills",
                    members: {
                        NavigationLink(value: NorwayMembersDestination()) {
                            NorwayMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: NorwayBillsDestination()) {
                            NorwayBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )

                RowDivider()
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                countrySection(
                    title: "France",
                    legislature: .france,
                    membersTitle: "Assemblée nationale",
                    billsTitle: "Assemblée nationale Bills",
                    members: {
                        NavigationLink(value: FranceMembersDestination()) {
                            FranceMembersRow()
                        }
                        .buttonStyle(.plain)
                    },
                    bills: {
                        NavigationLink(value: FranceBillsDestination()) {
                            FranceBillsRow()
                        }
                        .buttonStyle(.plain)
                    }
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .navigationTitle("Other Legislatures")
        .navigationBarTitleDisplayMode(.inline)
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
        .navigationDestination(for: AustraliaMembersDestination.self) { _ in
            AustraliaMembersView()
        }
        .navigationDestination(for: AustraliaBillsDestination.self) { _ in
            AustraliaBillsFeedView()
        }
        .navigationDestination(for: GermanyMembersDestination.self) { _ in
            GermanyMembersView()
        }
        .navigationDestination(for: GermanyBillsDestination.self) { _ in
            GermanyBillsFeedView()
        }
        .navigationDestination(for: BrazilMembersDestination.self) { _ in
            BrazilMembersView()
        }
        .navigationDestination(for: BrazilBillsDestination.self) { _ in
            BrazilBillsFeedView()
        }
        .navigationDestination(for: NetherlandsMembersDestination.self) { _ in
            NetherlandsMembersView()
        }
        .navigationDestination(for: NetherlandsBillsDestination.self) { _ in
            NetherlandsBillsFeedView()
        }
        .navigationDestination(for: SwedenMembersDestination.self) { _ in
            SwedenMembersView()
        }
        .navigationDestination(for: SwedenBillsDestination.self) { _ in
            SwedenBillsFeedView()
        }
        .navigationDestination(for: NorwayMembersDestination.self) { _ in
            NorwayMembersView()
        }
        .navigationDestination(for: NorwayBillsDestination.self) { _ in
            NorwayBillsFeedView()
        }
        .navigationDestination(for: FranceMembersDestination.self) { _ in
            FranceMembersView()
        }
        .navigationDestination(for: FranceBillsDestination.self) { _ in
            FranceBillsFeedView()
        }
    }

    /// One country's block: a header plus its Members and Bills rows,
    /// separated by a hairline, matching the layout the country sections had
    /// when they lived directly in `RepresentativesView`. The rows are wrapped
    /// in `PoliticaPlusGate` unless `legislature` is the device region's free
    /// one, in which case they're shown open.
    @ViewBuilder
    private func countrySection<Members: View, Bills: View>(
        title: LocalizedStringKey,
        legislature: HomeFeedLegislature,
        membersTitle: LocalizedStringKey,
        billsTitle: LocalizedStringKey,
        @ViewBuilder members: @escaping () -> Members,
        @ViewBuilder bills: @escaping () -> Bills
    ) -> some View {
        SectionSubheader(title: title)

        if legislature == freeLegislature {
            members()

            RowDivider()

            bills()
        } else {
            PoliticaPlusGate(
                store: politicaPlusStore,
                title: membersTitle,
                systemImage: "building.columns.fill",
                content: members
            )

            RowDivider()

            PoliticaPlusGate(
                store: politicaPlusStore,
                title: billsTitle,
                systemImage: "doc.text.fill",
                content: bills
            )
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        OtherLegislaturesView(politicaPlusStore: PoliticaPlusStore())
    }
}
#endif
