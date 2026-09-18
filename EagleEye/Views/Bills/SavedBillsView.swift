//
//  SavedBillsView.swift
//  EagleEye
//
//  A list of the bills the user has bookmarked from `BillDetailView`, so a
//  followed bill stays reachable after it scrolls out of the home feed.
//  Presented as a sheet from `HomeFeedView`'s toolbar.
//

import SwiftUI

struct SavedBillsView: View {
    @Environment(BookmarksStore.self) private var bookmarksStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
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
            .navigationTitle("Saved Bills")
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
}

#if DEBUG
#Preview {
    SavedBillsView()
        .environment(BookmarksStore())
        .environment(StancesStore())
}
#endif
