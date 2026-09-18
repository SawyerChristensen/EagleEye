//
//  HouseFloorView.swift
//  EagleEye
//
//  "On the House Floor This Week" — the measures the House has scheduled,
//  grouped under the Clerk's own headings. Each one opens the bill's normal
//  detail screen, where the user can take a stance and contact their
//  representative while the vote is still ahead.
//

import SwiftUI

/// Navigation value for pushing the floor schedule onto the home stack.
struct HouseFloorDestination: Hashable {
    let schedule: HouseFloorSchedule
}

struct HouseFloorView: View {
    let schedule: HouseFloorSchedule

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Week of \(schedule.weekOf.formatted(.dateTime.month(.wide).day()))")
                        .font(.title3.bold())
                    Text("Scheduled by House leadership and subject to change. A listed bill may not reach a vote, and others can be added.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let updated = schedule.lastUpdated {
                        Text("Updated \(updated.formatted(.dateTime.month().day().hour().minute()))")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .listRowSeparator(.hidden)
            }

            ForEach(schedule.categories) { category in
                Section {
                    ForEach(category.items) { item in
                        HouseFloorRow(item: item)
                    }
                } header: {
                    // The Clerk's heading, shown as published (English only).
                    Text(verbatim: category.name)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("On the House Floor")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HouseFloorRow: View {
    let item: HouseFloorItem

    var body: some View {
        if let reference = item.reference {
            NavigationLink(value: reference) { label }
        } else if let url = item.textURL {
            Link(destination: url) { label }
                .foregroundStyle(.primary)
        } else {
            label
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: item.label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(verbatim: item.title.isEmpty ? item.label : item.title)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// The row in the home briefing that leads to the schedule.
struct HouseFloorBriefingRow: View {
    let schedule: HouseFloorSchedule
    /// True once the House has left for the week (or longer): the votes are no
    /// longer ahead, so the row stops urging the user to weigh in before them.
    let isHouseAway: Bool
    /// A plain button rather than a `NavigationLink`: this row shares one List
    /// row with other tappable content, where a nested link draws a second
    /// chevron and doesn't reliably fire.
    let onOpen: () -> Void

    @ScaledMetric(relativeTo: .title) private var columnWidth: CGFloat = 48
    @ScaledMetric(relativeTo: .title3) private var iconDiameter: CGFloat = 36

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "list.bullet.clipboard.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: iconDiameter, height: iconDiameter)
                    .background(Color.orange.gradient, in: .circle)
                    .frame(width: columnWidth)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("On the House floor this week")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(isHouseAway
                         ? String(localized: "\(schedule.itemCount) measures were scheduled. See what came up.", comment: "Subtitle of the House floor row once the House has finished for the week. Placeholder is a count.")
                         : String(localized: "\(schedule.itemCount) measures scheduled. Weigh in before the vote.", comment: "Subtitle of the House floor row while votes are still ahead. Placeholder is a count."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}
