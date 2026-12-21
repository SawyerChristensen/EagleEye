//
//  StateLegislatorsView.swift
//  EagleEye
//
//  A state's legislature roster, both chambers, pushed from the "Your
//  Representatives" tab's State Legislature section (behind Politica+). Mirrors
//  `RepresentativesView`'s list conventions (`RowDivider`, `SectionSubheader`).
//

import SwiftUI

/// Identifies which state's legislature to load — the navigation value pushed
/// from `RepresentativesView`'s State Legislature row.
struct StateLegislatureDestination: Hashable {
    /// Two-letter postal code, matching `Governor.state`.
    let state: String
}

struct StateLegislatorsView: View {
    let state: String

    @State private var store = StateLegislatorsStore()
    /// Case-insensitive substring filter over both chambers (name + district).
    /// A `safeAreaInset` capsule `TextField` rather than `.searchable`, matching
    /// the shared `LegislatureMembersView` roster filter.
    @State private var query = ""

    private var upperChamber: [StateLegislator] {
        filtered(store.legislators.filter { $0.chamber == .upper })
    }

    private var lowerChamber: [StateLegislator] {
        filtered(store.legislators.filter { $0.chamber == .lower })
    }

    /// `members` narrowed to the current `query` — a case-insensitive substring
    /// match against the legislator's name and district, so a name or a district
    /// number both filter. Empty query ⇒ the chamber unchanged.
    private func filtered(_ members: [StateLegislator]) -> [StateLegislator] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return members }
        return members.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.district.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        Group {
            if store.legislators.isEmpty && store.isLoading {
                ProgressView("Loading legislature…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.legislators.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let upper = upperChamber
                let lower = lowerChamber
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        chamberSection(title: "Senate", members: upper)
                        chamberSection(title: "House", members: lower)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
                .refreshable {
                    await store.load(forState: state)
                }
                .overlay {
                    if upper.isEmpty && lower.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
        }
        .safeAreaInset(edge: .top) {
            if !store.legislators.isEmpty {
                searchField
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(AppBar.fill)
            }
        }
        .navigationTitle("\(MapBoundary.stateName(for: state)) Legislature")
        .navigationBarTitleDisplayMode(.inline)
        // The search band is opaque; so is the bar over it.
        .solidTopBar()
        .navigationDestination(for: StateLegislator.self) { legislator in
            StateLegislatorDetailView(legislator: legislator)
        }
        .task(id: state) {
            await store.load(forState: state)
        }
    }

    @ViewBuilder
    private func chamberSection(title: LocalizedStringKey, members: [StateLegislator]) -> some View {
        if !members.isEmpty {
            SectionSubheader(title: title)

            ForEach(members.indices, id: \.self) { index in
                NavigationLink(value: members[index]) {
                    StateLegislatorRow(legislator: members[index])
                }
                .buttonStyle(.plain)

                if index < members.count - 1 {
                    RowDivider()
                }
            }
        }
    }

    /// The capsule search field pinned to the top inset, matching the shared
    /// `LegislatureMembersView` roster filter.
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

    /// Shown when the roster is empty, worded to distinguish a build with no
    /// LegiScan key from a state LegiScan has no session for from a failed
    /// request from a genuinely empty roster — mirroring `GovernorDetailView`'s
    /// empty state. The retry button is hidden when retrying cannot help.
    private var emptyState: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text(emptyTitle)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                Text(emptyMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if store.loadFailure == .requestFailed || store.loadFailure == nil {
                Button {
                    Task { await store.load(forState: state) }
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

    /// The heading over the empty state — an error framing only when something
    /// actually went wrong.
    private var emptyTitle: LocalizedStringKey {
        switch store.loadFailure {
        case .notConfigured, .noSession, .requestFailed:
            "No legislature information found"
        case nil:
            "No legislators listed"
        }
    }

    /// The line under the heading, saying which of the four empty cases this is.
    private var emptyMessage: LocalizedStringKey {
        switch store.loadFailure {
        case .notConfigured:
            "State legislature data isn't available in this build."
        case .noSession:
            "LegiScan has no legislative session on file for this state."
        case .requestFailed:
            "Couldn't load the legislature. Check your connection and try again."
        case nil:
            "No legislators are listed for this state yet."
        }
    }
}

/// A single tappable state legislator, styled like `RepresentativeRow` but
/// with an initials-only avatar since `StateLegislator` carries no portrait.
private struct StateLegislatorRow: View {
    let legislator: StateLegislator

    private var initials: String {
        legislator.name
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(legislator.party.color.gradient)
                Text(initials)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 64, height: 64)

            VStack(alignment: .leading, spacing: 3) {
                Text(legislator.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("District \(legislator.district) · \(legislator.party.abbreviation)")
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
        .accessibilityLabel("\(legislator.name), \(legislator.roleDescription), District \(legislator.district)")
        .accessibilityAddTraits(.isButton)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        StateLegislatorsView(state: "CA")
    }
}
#endif
