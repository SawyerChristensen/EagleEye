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
    /// Case-insensitive substring filter over the roster (name + subtitle).
    /// A `safeAreaInset` `TextField` rather than `.searchable`, since the
    /// segmented house picker already lives in that same top inset.
    @State private var query = ""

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
                let members = filteredMembers
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionSubheader(verbatim: config.sectionTitle(house))

                        ForEach(members.indices, id: \.self) { index in
                            NavigationLink(value: members[index]) {
                                row(for: members[index])
                            }
                            .buttonStyle(.plain)

                            if index < members.count - 1 {
                                RowDivider()
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
                .refreshable {
                    await store.load { try await load(house) }
                }
                .overlay {
                    if members.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
        }
        .safeAreaInset(edge: .top) {
            if !config.houses.isEmpty || !store.items.isEmpty {
                VStack(spacing: 8) {
                    if !config.houses.isEmpty {
                        Picker("House", selection: $house) {
                            ForEach(config.houses.indices, id: \.self) { index in
                                Text(config.houses[index].label)
                                    .tag(config.houses[index].value as House?)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    if !store.items.isEmpty {
                        searchField
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(AppBar.fill)
            }
        }
        .navigationTitle(config.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        // The house picker and search band is opaque; so is the bar over it.
        .solidTopBar()
        .navigationDestination(for: Member.self, destination: detail)
        .task(id: house) {
            await store.load { try await load(house) }
        }
    }

    /// `store.items` narrowed to the current `query` — a case-insensitive
    /// substring match against the row title and subtitle, so a name,
    /// constituency, or party all filter. Empty query ⇒ the full roster.
    private var filteredMembers: [Member] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return store.items }
        return store.items.filter {
            config.rowTitle($0).localizedCaseInsensitiveContains(trimmed)
                || config.rowSubtitle($0).localizedCaseInsensitiveContains(trimmed)
        }
    }

    /// The capsule search field pinned under the house picker, matching
    /// `BillSearchView`'s inset field.
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search by name", text: $query)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(.systemGray6), in: .capsule)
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

    /// Shown when the roster came back empty, worded per case: a build with no
    /// API key for this legislature's source says so and drops the useless
    /// "Try Again" button; a failed request keeps the button and its detail
    /// line; a genuinely empty roster keeps the neutral heading. Mirrors
    /// `StateLegislatorsView`'s empty state.
    private var noMembersFound: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text(emptyTitle)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                if let emptyMessage {
                    Text(emptyMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else if let statusMessage = store.statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if showsRetry {
                Button {
                    Task { await store.load { try await load(house) } }
                } label: {
                    Text("Try Again")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: 200)
            }
        }
        .padding(.horizontal, 32)
    }

    /// The heading over the empty roster — "needs an API key" when the source is
    /// unconfigured or absent, the neutral "No members found" otherwise.
    private var emptyTitle: LocalizedStringKey {
        switch store.loadFailure {
        case .notConfigured, .sourceUnavailable:
            "Live data needs an API key"
        case .requestFailed, nil:
            "No members found"
        }
    }

    /// A fixed explanatory line for the cases a raw `statusMessage` can't
    /// describe; `nil` falls back to `store.statusMessage` (a `.requestFailed`
    /// detail) or nothing (a genuinely empty roster).
    private var emptyMessage: LocalizedStringKey? {
        switch store.loadFailure {
        case .notConfigured, .sourceUnavailable:
            "This legislature's roster isn't available in this build."
        case .requestFailed, nil:
            nil
        }
    }

    /// Retrying only helps when a request actually failed or the roster was
    /// simply empty — not when there is no key or no source to reach.
    private var showsRetry: Bool {
        switch store.loadFailure {
        case .notConfigured, .sourceUnavailable: false
        case .requestFailed, nil: true
        }
    }
}
