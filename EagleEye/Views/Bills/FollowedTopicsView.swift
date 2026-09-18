//
//  FollowedTopicsView.swift
//  EagleEye
//
//  The picker for the policy areas the user follows — all 32 Library of
//  Congress areas, each a toggle. Opened from the star beside the home feed's
//  topic chips.
//

import SwiftUI

struct FollowedTopicsView: View {
    @Environment(FollowedTopicsStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Areas in the order of their *localized* names, so the list reads
    /// alphabetically in the user's language rather than in English.
    private var areas: [PolicyArea] {
        PolicyArea.allCases.sorted {
            PolicyArea.localizedName(for: $0.rawValue)
                .localizedStandardCompare(PolicyArea.localizedName(for: $1.rawValue)) == .orderedAscending
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(areas, id: \.self) { area in
                        Button {
                            store.toggle(area.rawValue)
                            Haptics.selection()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: area.symbolName)
                                    .frame(width: 26)
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                                Text(PolicyArea.localizedName(for: area.rawValue))
                                    .foregroundStyle(.primary)
                                Spacer(minLength: 0)
                                Image(systemName: store.isFollowing(area.rawValue) ? "star.fill" : "star")
                                    .foregroundStyle(store.isFollowing(area.rawValue) ? Color.yellow : Color.secondary)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(store.isFollowing(area.rawValue) ? .isSelected : [])
                    }
                } footer: {
                    Text("Bills in the topics you follow get their own filter in the feed, and you're notified when one passes a chamber, reaches the president, or becomes law.")
                }
            }
            .navigationTitle("Topics You Follow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        // Following something is the moment alerts become
                        // useful, so it's the moment to ask for permission.
                        if !store.topics.isEmpty {
                            Task { await LocalNotifications.ensureAuthorized() }
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    FollowedTopicsView()
        .environment(FollowedTopicsStore())
}
#endif
