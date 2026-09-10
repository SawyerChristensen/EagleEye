//
//  OtherLegislaturesView.swift
//  EagleEye
//
//  The "Other Legislatures" hub reached from a single always-visible row on the
//  "Your Representatives" tab. Collects the national-legislature entry points
//  (United Kingdom, Canada, Ireland, Australia, Germany, Brazil, Netherlands,
//  Sweden, Norway, France) that used to be hard-coded onto the bottom of the
//  delegation list — where a user with no U.S. delegation could never reach
//  them. Each country is a `SectionSubheader` plus its Members / Bills rows,
//  wrapped in `PoliticaPlusGate` and still pushing the same `*Destination`
//  navigation values — except the legislature this device's region reads for
//  free (see `HomeFeedLegislature.freeForCurrentRegion`), whose rows are shown
//  ungated.
//
//  The per-country content is one entry in `OtherLegislaturesView.countries`;
//  the hub loops over that array for both the section list and the matching
//  `.navigationDestination` handlers, so adding a country is a single array
//  element rather than a copied `countrySection(...)` block plus two
//  `.navigationDestination` modifiers.
//

import SwiftUI

/// The navigation value pushed from `RepresentativesView`'s single "Other
/// Legislatures" row. Carries no payload — the hub lists every available
/// country itself.
struct OtherLegislaturesDestination: Hashable {}

/// One country's entry in the Other Legislatures hub: the header / gate labels,
/// the two `NavigationLink` rows, and the pair of `.navigationDestination`
/// handlers those rows push to. Build entries with `make(...)`, which wraps each
/// country's four view types in the shared row and destination chrome.
struct CountryLegislatureConfig {
    /// Identifies the country and selects the one block shown ungated (see
    /// `HomeFeedLegislature.freeForCurrentRegion`).
    let legislature: HomeFeedLegislature
    /// `SectionSubheader` label — the legislature's own name.
    let title: LocalizedStringKey
    /// `PoliticaPlusGate` title for the Members row when gated.
    let membersTitle: LocalizedStringKey
    /// `PoliticaPlusGate` title for the Bills row when gated.
    let billsTitle: LocalizedStringKey
    /// The Members `NavigationLink` + row, ready to drop into the section.
    let membersRow: () -> AnyView
    /// The Bills `NavigationLink` + row, ready to drop into the section.
    let billsRow: () -> AnyView
    /// Applies this country's two `.navigationDestination(for:)` handlers to the
    /// hub's content.
    let destinations: (AnyView) -> AnyView

    /// Assembles an entry from a country's four view types, adding the shared
    /// `NavigationLink` + `.buttonStyle(.plain)` row chrome and the two
    /// `.navigationDestination` registrations the old hand-written hub repeated
    /// per country.
    static func make<
        MembersDest: Hashable, BillsDest: Hashable,
        MembersRow: View, BillsRow: View,
        MembersView: View, BillsView: View
    >(
        legislature: HomeFeedLegislature,
        title: LocalizedStringKey,
        membersTitle: LocalizedStringKey,
        billsTitle: LocalizedStringKey,
        membersDestination: MembersDest,
        billsDestination: BillsDest,
        @ViewBuilder membersRow: @escaping () -> MembersRow,
        @ViewBuilder billsRow: @escaping () -> BillsRow,
        @ViewBuilder membersView: @escaping () -> MembersView,
        @ViewBuilder billsView: @escaping () -> BillsView
    ) -> CountryLegislatureConfig {
        CountryLegislatureConfig(
            legislature: legislature,
            title: title,
            membersTitle: membersTitle,
            billsTitle: billsTitle,
            membersRow: {
                AnyView(
                    NavigationLink(value: membersDestination) { membersRow() }
                        .buttonStyle(.plain)
                )
            },
            billsRow: {
                AnyView(
                    NavigationLink(value: billsDestination) { billsRow() }
                        .buttonStyle(.plain)
                )
            },
            destinations: { content in
                AnyView(
                    content
                        .navigationDestination(for: MembersDest.self) { _ in membersView() }
                        .navigationDestination(for: BillsDest.self) { _ in billsView() }
                )
            }
        )
    }
}

struct OtherLegislaturesView: View {
    /// Gates every country's rows behind the Politica+ entitlement — except
    /// the one matching `freeLegislature`.
    var politicaPlusStore: PoliticaPlusStore

    /// The national legislature this device's region reads for free (see
    /// `HomeFeedLegislature.freeForCurrentRegion`). Its block in the hub is
    /// shown ungated; every other country stays behind Politica+, mirroring
    /// the Home feed's region-based split.
    private var freeLegislature: HomeFeedLegislature { .freeForCurrentRegion }

    /// Every country the hub lists, in display order. The `body` loop renders a
    /// `countrySection` per entry (hairline-separated) and folds every entry's
    /// `.navigationDestination` handlers onto the hub.
    static let countries: [CountryLegislatureConfig] = [
        .make(
            legislature: .unitedKingdom,
            title: "United Kingdom",
            membersTitle: "UK Parliament",
            billsTitle: "UK Parliament Bills",
            membersDestination: UKMembersDestination(),
            billsDestination: UKBillsDestination(),
            membersRow: { UKMembersRow() },
            billsRow: { UKBillsRow() },
            membersView: { UKMembersView() },
            billsView: { UKBillsFeedView() }
        ),
        .make(
            legislature: .canada,
            title: "Canada",
            membersTitle: "Parliament of Canada",
            billsTitle: "Parliament of Canada Bills",
            membersDestination: CanadaMembersDestination(),
            billsDestination: CanadaBillsDestination(),
            membersRow: { CanadaMembersRow() },
            billsRow: { CanadaBillsRow() },
            membersView: { CanadaMembersView() },
            billsView: { CanadaBillsFeedView() }
        ),
        .make(
            legislature: .ireland,
            title: "Ireland",
            membersTitle: "Oireachtas Éireann",
            billsTitle: "Oireachtas Éireann Bills",
            membersDestination: IrelandMembersDestination(),
            billsDestination: IrelandBillsDestination(),
            membersRow: { IrelandMembersRow() },
            billsRow: { IrelandBillsRow() },
            membersView: { IrelandMembersView() },
            billsView: { IrelandBillsFeedView() }
        ),
        .make(
            legislature: .australia,
            title: "Australia",
            membersTitle: "Parliament of Australia",
            billsTitle: "Parliament of Australia Bills",
            membersDestination: AustraliaMembersDestination(),
            billsDestination: AustraliaBillsDestination(),
            membersRow: { AustraliaMembersRow() },
            billsRow: { AustraliaBillsRow() },
            membersView: { AustraliaMembersView() },
            billsView: { AustraliaBillsFeedView() }
        ),
        .make(
            legislature: .germany,
            title: "Germany",
            membersTitle: "Deutscher Bundestag",
            billsTitle: "Deutscher Bundestag Bills",
            membersDestination: GermanyMembersDestination(),
            billsDestination: GermanyBillsDestination(),
            membersRow: { GermanyMembersRow() },
            billsRow: { GermanyBillsRow() },
            membersView: { GermanyMembersView() },
            billsView: { GermanyBillsFeedView() }
        ),
        .make(
            legislature: .brazil,
            title: "Brazil",
            membersTitle: "Câmara dos Deputados",
            billsTitle: "Câmara dos Deputados Bills",
            membersDestination: BrazilMembersDestination(),
            billsDestination: BrazilBillsDestination(),
            membersRow: { BrazilMembersRow() },
            billsRow: { BrazilBillsRow() },
            membersView: { BrazilMembersView() },
            billsView: { BrazilBillsFeedView() }
        ),
        .make(
            legislature: .netherlands,
            title: "Netherlands",
            membersTitle: "Tweede Kamer",
            billsTitle: "Tweede Kamer Bills",
            membersDestination: NetherlandsMembersDestination(),
            billsDestination: NetherlandsBillsDestination(),
            membersRow: { NetherlandsMembersRow() },
            billsRow: { NetherlandsBillsRow() },
            membersView: { NetherlandsMembersView() },
            billsView: { NetherlandsBillsFeedView() }
        ),
        .make(
            legislature: .sweden,
            title: "Sweden",
            membersTitle: "Riksdag",
            billsTitle: "Riksdag Bills",
            membersDestination: SwedenMembersDestination(),
            billsDestination: SwedenBillsDestination(),
            membersRow: { SwedenMembersRow() },
            billsRow: { SwedenBillsRow() },
            membersView: { SwedenMembersView() },
            billsView: { SwedenBillsFeedView() }
        ),
        .make(
            legislature: .norway,
            title: "Norway",
            membersTitle: "Storting",
            billsTitle: "Storting Bills",
            membersDestination: NorwayMembersDestination(),
            billsDestination: NorwayBillsDestination(),
            membersRow: { NorwayMembersRow() },
            billsRow: { NorwayBillsRow() },
            membersView: { NorwayMembersView() },
            billsView: { NorwayBillsFeedView() }
        ),
        .make(
            legislature: .france,
            title: "France",
            membersTitle: "Assemblée nationale",
            billsTitle: "Assemblée nationale Bills",
            membersDestination: FranceMembersDestination(),
            billsDestination: FranceBillsDestination(),
            membersRow: { FranceMembersRow() },
            billsRow: { FranceBillsRow() },
            membersView: { FranceMembersView() },
            billsView: { FranceBillsFeedView() }
        ),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(Self.countries.enumerated()), id: \.element.legislature.id) { pair in
                    if pair.offset > 0 {
                        RowDivider()
                            .padding(.top, 4)
                            .padding(.bottom, 12)
                    }
                    countrySection(pair.element)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .navigationTitle("Other Legislatures")
        .navigationBarTitleDisplayMode(.inline)
        .modifier(CountryDestinationsModifier())
    }

    /// One country's block: a header plus its Members and Bills rows, separated
    /// by a hairline, matching the layout the country sections had when they
    /// lived directly in `RepresentativesView`. The rows are wrapped in
    /// `PoliticaPlusGate` unless `legislature` is the device region's free one,
    /// in which case they're shown open.
    @ViewBuilder
    private func countrySection(_ country: CountryLegislatureConfig) -> some View {
        SectionSubheader(title: country.title)

        if country.legislature == freeLegislature {
            country.membersRow()

            RowDivider()

            country.billsRow()
        } else {
            PoliticaPlusGate(
                store: politicaPlusStore,
                title: country.membersTitle,
                systemImage: "building.columns.fill",
                content: country.membersRow
            )

            RowDivider()

            PoliticaPlusGate(
                store: politicaPlusStore,
                title: country.billsTitle,
                systemImage: "doc.text.fill",
                content: country.billsRow
            )
        }
    }
}

/// Folds every `OtherLegislaturesView.countries` entry's pair of
/// `.navigationDestination(for:)` handlers onto the hub, replacing the 20
/// hand-written modifiers.
private struct CountryDestinationsModifier: ViewModifier {
    func body(content: Content) -> some View {
        OtherLegislaturesView.countries.reduce(AnyView(content)) { view, country in
            country.destinations(view)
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
