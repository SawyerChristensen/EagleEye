//
//  BillTimelineSection.swift
//  EagleEye
//
//  The "History" section of a bill's detail screen: its milestones as a
//  vertical timeline, newest first, with the full procedural record one tap
//  away. Action text comes straight from Congress.gov and, like the summary,
//  is only published in English.
//

import SwiftUI

struct BillTimelineSection: View {
    let timeline: BillTimeline

    @State private var showsEverything = false

    private var actions: [BillAction] {
        showsEverything ? timeline.allActions : timeline.headline
    }

    /// Whether expanding would reveal anything the headline doesn't show.
    private var hasMore: Bool { timeline.allActions.count > timeline.headline.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("History")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    BillTimelineRow(
                        action: action,
                        isFirst: index == 0,
                        isLast: index == actions.count - 1,
                        isEmphasized: !showsEverything || action.isMilestone
                    )
                }
            }

            if hasMore {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { showsEverything.toggle() }
                } label: {
                    Label(
                        showsEverything
                            ? String(localized: "Show Milestones Only", comment: "Collapses a bill's history back to its key milestones.")
                            : String(localized: "Show All \(timeline.allActions.count) Actions", comment: "Expands a bill's history to every recorded action. Placeholder is the count."),
                        systemImage: showsEverything ? "chevron.up" : "chevron.down"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
            }
        }
    }
}

private struct BillTimelineRow: View {
    let action: BillAction
    let isFirst: Bool
    let isLast: Bool
    /// Milestones stay prominent when the full record is showing around them.
    let isEmphasized: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // The rail: a connecting line above and below the node.
            VStack(spacing: 0) {
                Rectangle()
                    .fill(isFirst ? .clear : Color.secondary.opacity(0.3))
                    .frame(width: 2, height: 6)
                Image(systemName: action.kind.symbolName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isEmphasized ? Color.white : Color.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        isEmphasized ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                        in: .circle
                    )
                Rectangle()
                    .fill(isLast ? .clear : Color.secondary.opacity(0.3))
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(action.date, format: .dateTime.month().day().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(action.text)
                    .font(isEmphasized ? .subheadline.weight(.medium) : .subheadline)
                    .foregroundStyle(isEmphasized ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)
            .padding(.bottom, 12)
            .accessibilityElement(children: .combine)
        }
    }
}
