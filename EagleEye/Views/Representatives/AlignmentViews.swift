//
//  AlignmentViews.swift
//  EagleEye
//
//  Presentation for a member's alignment with the user (see
//  `AlignmentCalculator`): the ring gauge, the profile's "Votes Your Way"
//  section, and the per-bill comparison rows.
//

import SwiftUI

// MARK: - Ring gauge

/// A circular gauge of how often a member voted the user's way. Tinted green
/// for mostly-aligned, orange for mixed, red for mostly-opposed; an empty gray
/// track with a dash until there's a vote to score.
struct AlignmentRing: View {
    let percent: Int?
    var diameter: CGFloat = 64
    var lineWidth: CGFloat = 7

    static func color(for percent: Int?) -> Color {
        guard let percent else { return .secondary }
        switch percent {
        case 67...: return .green
        case 34..<67: return .orange
        default: return .red
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: lineWidth)
            if let percent {
                Circle()
                    // A sliver even at 0%, so "never agreed" reads as a red
                    // score rather than as an empty, unscored ring.
                    .trim(from: 0, to: max(CGFloat(percent) / 100, 0.025))
                    .stroke(
                        Self.color(for: percent),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.smooth(duration: 0.6), value: percent)
            }
            Group {
                if let percent {
                    Text(percent, format: .percent.precision(.fractionLength(0)).scale(1))
                } else {
                    Text(verbatim: "–")
                }
            }
            .font(.system(size: diameter * 0.27, weight: .bold, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.7)
            .foregroundStyle(percent == nil ? .secondary : .primary)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

// MARK: - Profile section

/// The "Votes Your Way" card at the top of a member's Votes tab.
struct AlignmentSection: View {
    let memberName: String
    let score: AlignmentScore
    /// How many stances the user has taken overall, to tell "no stances yet"
    /// apart from "stances, but none on bills this member voted on".
    let totalStances: Int
    /// The member's votes couldn't be loaded, so an empty score means nothing
    /// about how they voted.
    var votesUnavailable = false

    var body: some View {
        ProfileSection(title: "Votes Your Way", systemImage: "person.fill.checkmark") {
            if score.comparisons.isEmpty {
                EmptyNote(emptyText)
            } else {
                HStack(spacing: 16) {
                    AlignmentRing(percent: score.percent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline)
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        if score.isPreliminary {
                            Text("Early read — take a stance on more bills for a fuller picture.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .accessibilityElement(children: .combine)

                Divider()

                VStack(spacing: 12) {
                    ForEach(score.comparisons) { comparison in
                        AlignmentComparisonRow(comparison: comparison)
                    }
                }
            }
        }
    }

    private var headline: String {
        guard score.decided > 0 else {
            return String(localized: "\(memberName) didn't take a side on the bills you've weighed in on.", comment: "Alignment summary when a member was present/absent for every vote the user has a stance on. Placeholder is the member's name.")
        }
        if score.decided == 1 {
            return score.agreed == 1
                ? String(localized: "Voted your way on the one bill you've both taken a side on.", comment: "Alignment summary when exactly one vote is comparable and the member agreed with the user.")
                : String(localized: "Voted against your stance on the one bill you've both taken a side on.", comment: "Alignment summary when exactly one vote is comparable and the member disagreed with the user.")
        }
        return String(localized: "Voted your way on \(score.agreed) of \(score.decided) bills you've weighed in on.", comment: "Alignment summary on a member's profile. First number is votes that matched the user's stance, second is total comparable votes.")
    }

    private var emptyText: String {
        if totalStances == 0 {
            return String(localized: "Mark bills Support or Oppose to see how often \(memberName) votes your way.", comment: "Empty state of the alignment card before the user has taken any stance. Placeholder is the member's name.")
        }
        if votesUnavailable {
            return String(localized: "Couldn't load \(memberName)'s votes, so there's nothing to compare yet.", comment: "Empty state of the alignment card when the member's votes couldn't be loaded (e.g. Senate.gov refused the request). Placeholder is the member's name.")
        }
        return String(localized: "\(memberName) hasn't had a recorded vote on any bill you've weighed in on yet.", comment: "Empty state of the alignment card when the user has stances but none overlap with this member's votes. Placeholder is the member's name.")
    }
}

/// One bill the user and the member both have a position on.
struct AlignmentComparisonRow: View {
    let comparison: AlignmentComparison

    private var symbol: (name: String, color: Color) {
        switch comparison.outcome {
        case .agreed: ("checkmark.circle.fill", .green)
        case .disagreed: ("xmark.circle.fill", .red)
        case .noPosition: ("minus.circle.fill", .secondary)
        }
    }

    var body: some View {
        NavigationLink(value: comparison.record.legislationRef) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol.name)
                    .foregroundStyle(symbol.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(comparison.record.billTitle)
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    /// e.g. "You: Support · Voted Yea".
    private var detail: String {
        let stance = comparison.record.stance.localizedName
        let position = comparison.position.localizedName
        return String(localized: "You: \(stance) · Voted \(position)", comment: "Caption on an alignment row. First placeholder is the user's stance (Support/Oppose), second is how the member voted (Yea/Nay/…).")
    }
}
