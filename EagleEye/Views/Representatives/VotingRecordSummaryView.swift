//
//  VotingRecordSummaryView.swift
//  EagleEye
//
//  A compact read of a member's recent floor behavior — how often they showed
//  up, and how their Yea / Nay / Present / missed votes split — computed from
//  the same passage votes the Voting History list below it shows. It describes
//  only those recent votes; it is not a career attendance figure, and the card
//  says so.
//

import SwiftUI

/// Counts over a member's recent passage votes.
struct VotingRecordSummary: Hashable {
    let yea: Int
    let nay: Int
    let present: Int
    let missed: Int

    init(votes: [VoteRecord]) {
        yea = votes.filter { $0.position == .yea }.count
        nay = votes.filter { $0.position == .nay }.count
        present = votes.filter { $0.position == .present }.count
        missed = votes.filter { $0.position == .notVoting }.count
    }

    var total: Int { yea + nay + present + missed }
    /// Votes the member actually cast, including "Present".
    var cast: Int { total - missed }

    /// Share of these votes the member cast, 0–100. `nil` with no votes.
    var participationPercent: Int? {
        guard total > 0 else { return nil }
        return Int((Double(cast) / Double(total) * 100).rounded())
    }
}

struct VotingRecordSummaryView: View {
    let summary: VotingRecordSummary

    var body: some View {
        ProfileSection(title: "Recent Record", systemImage: "chart.bar.xaxis") {
            if let participation = summary.participationPercent {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(participation, format: .percent.precision(.fractionLength(0)).scale(1))
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .monospacedDigit()
                        Text("participation")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)

                    bar

                    HStack(spacing: 14) {
                        legend(.green, summary.yea, "Yea")
                        legend(.red, summary.nay, "Nay")
                        if summary.present > 0 { legend(.orange, summary.present, "Present") }
                        legend(.gray, summary.missed, "Missed")
                    }

                    Text("Across this member's \(summary.total) most recent votes on final passage, shown below.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var bar: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                segment(.green, summary.yea, in: geo.size.width)
                segment(.red, summary.nay, in: geo.size.width)
                segment(.orange, summary.present, in: geo.size.width)
                segment(.gray, summary.missed, in: geo.size.width)
            }
        }
        .frame(height: 10)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func segment(_ color: Color, _ count: Int, in width: CGFloat) -> some View {
        if count > 0 {
            color.frame(width: width * CGFloat(count) / CGFloat(max(summary.total, 1)))
        }
    }

    private func legend(_ color: Color, _ count: Int, _ label: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(verbatim: "\(count)")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
