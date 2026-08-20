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
            .navigationDestination(for: Bill.self) { bill in
                BillDetailView(bill: bill)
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
                label: \.rawValue,
                icon: { _ in nil },
                selection: $progressFilter
            )
            if !availableTopics.isEmpty {
                FilterChipRow(
                    items: availableTopics,
                    label: { $0 },
                    icon: { PolicyArea.symbolName(for: $0) },
                    selection: $topicFilter
                )
            }
        }
        .padding(.vertical, 8)
        .background(.bar)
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

/// A horizontally scrolling row of single-select filter chips, with an "All"
/// chip that clears the selection back to `nil`.
private struct FilterChipRow<Item: Hashable>: View {
    let items: [Item]
    let label: (Item) -> String
    let icon: (Item) -> String?
    @Binding var selection: Item?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "All", systemImage: nil, isSelected: selection == nil) {
                    selection = nil
                }
                ForEach(items, id: \.self) { item in
                    chip(
                        title: label(item),
                        systemImage: icon(item),
                        isSelected: selection == item
                    ) {
                        selection = (selection == item) ? nil : item
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private func chip(
        title: String,
        systemImage: String?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.12), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview {
    BillSearchView(bills: SampleData.bills)
}
#endif
