//
//  SavedBillsView.swift
//  EagleEye
//
//  A list of the bills the user has bookmarked from `BillDetailView`, so a
//  followed bill stays reachable after it scrolls out of the home feed, plus a
//  second "Your Stances" list of every bill they've marked Support or Oppose.
//  Presented as a sheet from `HomeFeedView`'s toolbar.
//

import SwiftUI

struct SavedBillsView: View {
    @Environment(BookmarksStore.self) private var bookmarksStore
    @Environment(StancesStore.self) private var stancesStore
    @Environment(\.dismiss) private var dismiss

    /// The sheet's two lists: bills the user follows, and bills they've marked
    /// Support or Oppose.
    private enum Section: Hashable {
        case saved
        case stances
    }

    @State private var section: Section = .saved

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("List", selection: $section) {
                    Text("Saved").tag(Section.saved)
                    Text("Your Stances").tag(Section.stances)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                switch section {
                case .saved: savedList
                case .stances: stancesList
                }
            }
            .navigationTitle(section == .saved ? Text("Saved Bills") : Text("Your Stances"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Bill.self) { bill in
                BillDetailView(bill: bill)
            }
            .navigationDestination(for: LegislationRef.self) { reference in
                MemberBillDetailView(reference: reference)
            }
            // A bill's sponsors and cosponsors link to their profiles.
            .navigationDestination(for: RepresentativeRef.self) { reference in
                MemberProfileDeepLinkView(bioguideID: reference.bioguideID)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var savedList: some View {
        if bookmarksStore.bookmarkedBills.isEmpty {
            ContentUnavailableView {
                Label("No Saved Bills Yet", systemImage: "bookmark")
            } description: {
                Text("Tap the bookmark on any bill to follow it here.")
            }
        } else {
            List {
                ForEach(bookmarksStore.bookmarkedBills) { bill in
                    NavigationLink(value: bill) {
                        BillRow(bill: bill)
                    }
                    // Match the home feed: span the separator full-width.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .onDelete { offsets in
                    // Resolve the bills up front — `toggleBookmark`
                    // mutates `bookmarkedBills`, so the offsets would
                    // shift underneath a second lookup.
                    for bill in offsets.map({ bookmarksStore.bookmarkedBills[$0] }) {
                        bookmarksStore.toggleBookmark(for: bill)
                    }
                }
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private var stancesList: some View {
        let records = stancesStore.sortedRecords
        if records.isEmpty {
            ContentUnavailableView {
                Label("No Stances Yet", systemImage: "hand.thumbsup")
            } description: {
                Text("Mark any bill Support or Oppose to see how often your representatives vote your way.")
            }
        } else {
            List {
                ForEach(records) { record in
                    NavigationLink(value: record.legislationRef) {
                        StanceRow(record: record)
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .onDelete { offsets in
                    for record in offsets.map({ records[$0] }) {
                        stancesStore.remove(record)
                    }
                }
            }
            .listStyle(.plain)
        }
    }
}

/// One bill the user has weighed in on: its name, when, and which way.
private struct StanceRow: View {
    let record: StanceRecord

    private var tint: Color { record.stance == .support ? .green : .red }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.billTitle)
                    .font(.headline)
                Text(record.date, format: .dateTime.month().day().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Label(
                record.stance.localizedName,
                systemImage: record.stance == .support ? "hand.thumbsup.fill" : "hand.thumbsdown.fill"
            )
            .font(.caption.bold())
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.15), in: .capsule)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    SavedBillsView()
        .environment(BookmarksStore())
        .environment(StancesStore())
}
#endif
