//
//  LegislatureMembersView.swift
//  EagleEye
//
//  The shared roster screen for a single national legislature, replacing the
//  near-identical `UKMembersView` / `CanadaMembersView` / `IrelandMembersView`
//  bodies. Each per-country view now supplies only a `LegislatureMembersConfig`
//  (title + a house-picker spec + a few closures), the `currentMembers(…)` call
//  as `load`, and a `detail` builder; the picker / loading / error / list
//  plumbing and the member row live here once. Follows `StateLegislatorsView`'s
//  list conventions (`SectionSubheader`, `RowDivider`, the "nothing loaded"
//  empty state). See `docs/InternationalLegislatureSharedComponents.md`.
//

import SwiftUI

/// Per-country configuration for `LegislatureMembersView` — everything that
/// varied between the three `*MembersView` files beyond identifiers. The
/// `partyColor` / `initials` closures forward to the per-country `<C>Member`
/// extensions (also used by the detail screens), which stay where they are.
struct LegislatureMembersConfig<Member: Identifiable & Hashable, House: Hashable> {
    let navigationTitle: LocalizedStringKey
    /// Segmented picker options, in order. Empty ⇒ no picker (Canada, whose
    /// service exposes only the elected Commons). The labels are fixed chrome
    /// ("Commons" / "Lords" / "Dáil" / "Seanad"), so they localize.
    let houses: [(label: LocalizedStringKey, value: House)]
    /// Section header text for the current picker selection (`nil` before the
    /// picker seeds, or always for a picker-less legislature).
    let sectionTitle: (House?) -> String
    let partyColor: (Member) -> Color
    let initials: (Member) -> String
    let rowTitle: (Member) -> String
    /// The one-line subtitle under the name (`constituency ?? party` for all
    /// three today).
    let rowSubtitle: (Member) -> String
    let rowAccessibilityLabel: (Member) -> String
}

/// The roster for one national legislature: the three-way loading / error /
/// list body (plus an optional house picker) that `UK/Canada/IrelandMembersView`
/// each carried verbatim.
struct LegislatureMembersView<Member: Identifiable & Hashable, House: Hashable, Detail: View>: View {
    let config: LegislatureMembersConfig<Member, House>
    /// Fetches the roster for the given picker selection (`nil` for a
    /// picker-less legislature). The per-country sort lives inside this closure.
    let load: (House?) async throws -> [Member]
    @ViewBuilder let detail: (Member) -> Detail

    @State private var store = LegislatureListStore<Member>()
    @State private var house: House?

    init(
        config: LegislatureMembersConfig<Member, House>,
        load: @escaping (House?) async throws -> [Member],
        @ViewBuilder detail: @escaping (Member) -> Detail
    ) {
        self.config = config
        self.load = load
        self.detail = detail
        _house = State(initialValue: config.houses.first?.value)
    }

    var body: some View {
        Group {
            if store.items.isEmpty && store.isLoading {
                ProgressView("Loading members…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.items.isEmpty {
                noMembersFound
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionSubheader(verbatim: config.sectionTitle(house))

                        ForEach(store.items.indices, id: \.self) { index in
                            NavigationLink(value: store.items[index]) {
                                row(for: store.items[index])
                            }
                            .buttonStyle(.plain)

                            if index < store.items.count - 1 {
                                RowDivider()
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            }
        }
        .safeAreaInset(edge: .top) {
            if !config.houses.isEmpty {
                Picker("House", selection: $house) {
                    ForEach(config.houses.indices, id: \.self) { index in
                        Text(config.houses[index].label)
                            .tag(config.houses[index].value as House?)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.bar)
            }
        }
        .navigationTitle(config.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Member.self, destination: detail)
        .task(id: house) {
            await store.load { try await load(house) }
        }
    }

    /// A single tappable member, styled like `StateLegislatorRow` with an
    /// initials-only avatar since portraits aren't wired into this scaffolding
    /// yet.
    private func row(for member: Member) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(config.partyColor(member).gradient)
                Text(config.initials(member))
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 64, height: 64)

            VStack(alignment: .leading, spacing: 3) {
                Text(config.rowTitle(member))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(config.rowSubtitle(member))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(config.rowAccessibilityLabel(member))
        .accessibilityAddTraits(.isButton)
    }

    /// Shown when the roster failed to load (the upstream source was unreachable
    /// or returned an error status).
    private var noMembersFound: some View {
        VStack(spacing: 6) {
            Text("No members found")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if let statusMessage = store.statusMessage {
                Text(statusMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 32)
    }
}
