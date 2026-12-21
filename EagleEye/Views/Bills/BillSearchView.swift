//
//  BillSearchView.swift
//  EagleEye
//
//  Search across the bills already loaded into the home feed, by title,
//  description, legislative progress, and topic.
//

import SwiftUI

/// How far along a bill is, folded into the small set of buckets shown as
/// filter chips. Mirrors the stages `StatusBadge` renders, plus a separate
/// "Failed" bucket for bills a floor vote defeated — orthogonal to `status`,
/// since a failed bill still records the furthest stage it reached.
private enum ProgressFilter: String, CaseIterable, Identifiable {
    case introduced = "Introduced"
    case inCommittee = "In Committee"
    case passedChamber = "Passed a Chamber"
    case toPresident = "To President"
    case enacted = "Enacted"
    case failed = "Failed"

    var id: String { rawValue }

    /// Whether `bill` falls into this bucket.
    func matches(_ bill: Bill) -> Bool {
        if self == .failed { return bill.failed }
        guard !bill.failed else { return false }
        switch bill.status {
        case .introduced: return self == .introduced
        case .inCommittee: return self == .inCommittee
        case .passedHouse, .passedSenate: return self == .passedChamber
        case .toPresident: return self == .toPresident
        case .enacted: return self == .enacted
        }
    }
}

/// A modal search screen over the bills already loaded into the home feed.
/// Filters by title/description text, legislative progress, and topic — all
/// client-side, since the feed's bills are already resident in memory.
struct BillSearchView: View {
    let bills: [Bill]

    @State private var searchText = ""
    @State private var progressFilter: ProgressFilter?
    @State private var topicFilter: String?
    @Environment(\.dismiss) private var dismiss

    /// Topics actually present among `bills`, alphabetized, so the filter
    /// never offers a chip with zero matches.
    private var availableTopics: [String] {
        Set(bills.flatMap(\.topics)).sorted()
    }

    private var results: [Bill] {
        bills.filter { bill in
            let matchesText = searchText.isEmpty
                || bill.displayName.localizedCaseInsensitiveContains(searchText)
                || bill.summary.localizedCaseInsensitiveContains(searchText)
            let matchesProgress = progressFilter?.matches(bill) ?? true
            let matchesTopic = topicFilter.map(bill.topics.contains) ?? true
            return matchesText && matchesProgress && matchesTopic
        }
    }

    var body: some View {
        NavigationStack {
            // `List` stays mounted even with zero rows — swapping it out for a
            // different view type when results empty out was tearing down the
            // rest of the content area (including the search field above it)
            // and dismissing the keyboard mid-search. The "no results" state is
            // an overlay instead, so the view hierarchy never restructures.
            List(results) { bill in
                NavigationLink(value: bill) {
                    BillRow(bill: bill)
                }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            }
            .listStyle(.plain)
            .overlay {
                if results.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                filterChips
            }
            .navigationTitle("Search Bills")
            .navigationBarTitleDisplayMode(.inline)
            // The filter band is opaque; so is the bar over it.
            .solidTopBar()
            .navigationDestination(for: Bill.self) { bill in
                BillDetailView(bill: bill)
            }
            // A bill's sponsors and cosponsors link to their profiles, and a
            // profile's votes link back to bills.
            .navigationDestination(for: RepresentativeRef.self) { reference in
                MemberProfileDeepLinkView(bioguideID: reference.bioguideID)
            }
            .navigationDestination(for: LegislationRef.self) { reference in
                MemberBillDetailView(reference: reference)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var filterChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            searchField
            FilterChipRow(
                items: ProgressFilter.allCases,
                label: { String(localized: String.LocalizationValue($0.rawValue)) },
                icon: { _ in nil },
                selection: $progressFilter
            )
            if !availableTopics.isEmpty {
                FilterChipRow(
                    items: availableTopics,
                    label: { PolicyArea.localizedName(for: $0) },
                    icon: { PolicyArea.symbolName(for: $0) },
                    selection: $topicFilter
                )
            }
        }
        .padding(.vertical, 8)
        .background(AppBar.fill)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search title or description", text: $searchText)
                .textFieldStyle(.plain)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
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
        .padding(.horizontal)
    }
}

#if DEBUG
#Preview {
    BillSearchView(bills: SampleData.bills)
}
#endif
