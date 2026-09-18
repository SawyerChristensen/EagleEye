//
//  MemberSearchView.swift
//  EagleEye
//
//  "Find a Member" — search every sitting senator and representative by name or
//  state, not just the user's own three. Runs over the nationwide rosters the
//  map already loads and caches (`NationalHouseDirectory` /
//  `NationalSenateDirectory`), so it costs no requests of its own; opening a
//  result lands on the normal profile, which fills in its detail on demand.
//

import SwiftUI

/// Navigation value for pushing the member search onto the Your Reps stack.
struct MemberSearchDestination: Hashable {}

enum MemberSearch {
    /// Which chamber(s) to search.
    enum Scope: String, CaseIterable, Identifiable {
        case all, senate, house
        var id: Self { self }

        var title: String {
            switch self {
            case .all: String(localized: "All", comment: "Filter chip that clears the filter and shows every bill.")
            case .senate: Chamber.senate.localizedName
            case .house: Chamber.house.localizedName
            }
        }
    }

    /// Members matching `query` within `scope`, senators first, then by state
    /// and district, then name. Every whitespace-separated term must match
    /// somewhere in the member's name, state (code or full name), or party, so
    /// "texas cruz" and "D oregon" both work. Matching ignores case and accents.
    static func results(in members: [Representative], query: String, scope: Scope) -> [Representative] {
        let terms = fold(query).split(separator: " ").map(String.init)
        return members
            .filter { member in
                switch scope {
                case .all: true
                case .senate: member.office == .senator
                case .house: member.office == .representative
                }
            }
            .filter { member in
                guard !terms.isEmpty else { return true }
                let words = searchWords(for: member)
                let stateCode = fold(postalCode(for: member))
                return terms.allSatisfy { term in
                    // A lone letter means party ("d", "r", "i").
                    if term.count == 1 { return fold(member.party.abbreviation) == term }
                    // A state's postal code means that state and nothing else:
                    // as a substring, "ca" is inside "republican" and "or"
                    // inside "senator".
                    if allStateCodes.contains(term) { return stateCode == term }
                    // Otherwise match the start of any word, so "bon" finds
                    // Bonamici but "or" no longer finds every senator.
                    return words.contains { $0.hasPrefix(term) }
                }
            }
            .sorted(by: ordering)
    }

    /// The folded words a multi-letter term may prefix-match: the member's
    /// name, their state's full name, party, and title.
    /// The member's two-letter code. The rosters carry `state` as a code for
    /// some members and a full name ("Oregon") for others.
    static func postalCode(for member: Representative) -> String {
        SenateService.stateCode(for: member.state) ?? Representative.jurisdictionCode(for: member.state)
    }

    static func searchWords(for member: Representative) -> [String] {
        let code = postalCode(for: member)
        let fullName = MapBoundary.stateName(for: code)
        return fold([member.name, fullName, member.party.rawValue, member.officeTitle].joined(separator: " "))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }

    /// Every two-letter code the rosters use, folded for comparison.
    private static let allStateCodes: Set<String> = {
        let states = ["AL","AK","AZ","AR","CA","CO","CT","DE","FL","GA","HI","ID","IL","IN","IA","KS","KY","LA","ME","MD","MA","MI","MN","MS","MO","MT","NE","NV","NH","NJ","NM","NY","NC","ND","OH","OK","OR","PA","RI","SC","SD","TN","TX","UT","VT","VA","WA","WV","WI","WY"]
        return Set((states + Array(Representative.nonVotingDelegateJurisdictionCodes)).map { $0.lowercased() })
    }()

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
    }

    private static func ordering(_ lhs: Representative, _ rhs: Representative) -> Bool {
        if lhs.office != rhs.office { return lhs.office == .senator }
        let lhsState = MapBoundary.stateName(for: postalCode(for: lhs))
        let rhsState = MapBoundary.stateName(for: postalCode(for: rhs))
        if lhsState != rhsState { return lhsState < rhsState }
        if lhs.district != rhs.district { return (lhs.district ?? 0) < (rhs.district ?? 0) }
        return lhs.name < rhs.name
    }
}

struct MemberSearchView: View {
    let houseDirectory: NationalHouseDirectory
    let senateDirectory: NationalSenateDirectory

    @State private var query = ""
    @State private var scope: MemberSearch.Scope = .all
    @State private var isLoading = false

    private var allMembers: [Representative] {
        senateDirectory.members + houseDirectory.members
    }

    private var results: [Representative] {
        MemberSearch.results(in: allMembers, query: query, scope: scope)
    }

    var body: some View {
        Group {
            if allMembers.isEmpty {
                if isLoading {
                    ProgressView("Loading members…")
                } else {
                    ContentUnavailableView(
                        "Members Unavailable",
                        systemImage: "person.crop.circle.badge.exclamationmark",
                        description: Text("The list of members of Congress couldn't be loaded. Check your connection and try again.")
                    )
                }
            } else if results.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List(results) { member in
                    NavigationLink(value: member) {
                        MemberSearchRow(member: member)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Find a Member")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Name, state, or party"))
        .searchScopes($scope) {
            ForEach(MemberSearch.Scope.allCases) { scope in
                Text(scope.title).tag(scope)
            }
        }
        .autocorrectionDisabled()
        .task {
            // Normally already warm from the launch prefetch; this covers
            // opening search before that finishes (or after it failed).
            guard allMembers.isEmpty else { return }
            isLoading = true
            async let house: Void = houseDirectory.loadIfNeeded()
            async let senate: Void = senateDirectory.loadIfNeeded()
            _ = await (house, senate)
            isLoading = false
        }
    }
}

private struct MemberSearchRow: View {
    let member: Representative

    var body: some View {
        HStack(spacing: 12) {
            RepresentativePortrait(representative: member, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.name)
                    .font(.headline)
                Text(member.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
