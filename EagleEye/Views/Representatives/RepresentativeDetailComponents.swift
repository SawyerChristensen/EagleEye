//
//  RepresentativeDetailComponents.swift
//  EagleEye
//
//  Reusable presentation pieces for `RepresentativeDetailView` — the titled
//  section card, the collapsing bill/vote lists, and the individual row views.
//  Kept in their own file so the profile screen itself stays focused on the
//  tab layout and on-demand enrichment.
//

import SwiftUI

// MARK: - Section scaffolding

/// A titled card-style block used for each profile section.
struct ProfileSection<Content: View>: View {
    /// A key, not a `String`: a `String` here renders verbatim and the section
    /// titles silently stay English in every other locale.
    let title: LocalizedStringKey
    let systemImage: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
    }
}

struct EmptyNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}

/// A titled list of bills that collapses to a few rows when long, fading the
/// overflow under a gradient with a chevron to expand or collapse it.
struct BillGroup: View {
    let title: String
    let bills: [LegislationRef]

    /// Height of the collapsed list — enough to show a few bills before fading.
    private let collapsedHeight: CGFloat = 132
    /// Only worth collapsing once there are more bills than fit comfortably.
    private var isCollapsible: Bool { bills.count > 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(title) (\(bills.count))")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            if bills.isEmpty {
                EmptyNote("None.")
            } else if isCollapsible {
                Collapsible(collapsedHeight: collapsedHeight, accessibilityNoun: "\(title.lowercased()) bills") {
                    billRows
                }
            } else {
                billRows
            }
        }
    }

    private var billRows: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(bills) { bill in
                billRow(bill)
            }
        }
    }

    /// A single bill. When the reference carries identifiers, the whole row is a
    /// link to the bill's detail screen with a trailing chevron; otherwise (e.g.
    /// sample data) it's a plain label.
    @ViewBuilder
    private func billRow(_ bill: LegislationRef) -> some View {
        if bill.isNavigable {
            NavigationLink(value: bill) {
                HStack(spacing: 8) {
                    label(for: bill)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
        } else {
            label(for: bill)
        }
    }

    private func label(for bill: LegislationRef) -> some View {
        Label(bill.displayTitle, systemImage: "checkmark.seal")
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Wraps a tall list so it collapses to a few rows behind a fading edge, with a
/// chevron to expand or collapse. Shared by the bills and voting-history
/// sections so they animate and look identical.
struct Collapsible<Content: View>: View {
    let collapsedHeight: CGFloat
    /// Plural noun used in the expand/collapse accessibility label, e.g. "votes".
    let accessibilityNoun: String
    @ViewBuilder let content: () -> Content

    @State private var isExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            if isExpanded {
                content()
                expandButton
                    .padding(.top, 10)
            } else {
                ZStack(alignment: .bottom) {
                    content()
                        .frame(maxHeight: collapsedHeight, alignment: .top)
                        .clipped()
                        .mask(fadeMask)

                    expandButton
                }
            }
        }
    }

    /// Fades the bottom of the collapsed content out so the cut-off row trails
    /// off rather than ending abruptly.
    private var fadeMask: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.6),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var expandButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) { isExpanded.toggle() }
        } label: {
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(8)
                .background(.thinMaterial, in: .circle)
                .overlay(Circle().strokeBorder(.quaternary, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? "Show fewer \(accessibilityNoun)" : "Show all \(accessibilityNoun)")
    }
}

// MARK: - Rows

/// A single vote in the voting-history tab. Shows the measure's full title, the
/// date, and how the member voted. When the bill can be resolved the whole row
/// links to its detail screen — the same one the home feed opens.
struct VoteRow: View {
    let vote: VoteRecord

    private var color: Color {
        switch vote.position {
        case .yea: .green
        case .nay: .red
        case .present: .orange
        case .notVoting: .secondary
        }
    }

    var body: some View {
        if let ref = vote.legislationRef {
            NavigationLink(value: ref) {
                content(showChevron: true)
            }
            .buttonStyle(.plain)
        } else {
            content(showChevron: false)
        }
    }

    private func content(showChevron: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(vote.billTitle)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(vote.date, format: .dateTime.month().day().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(vote.position.localizedName)
                .font(.caption.bold())
                .foregroundStyle(color)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(color.opacity(0.15), in: .capsule)

            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The "Beats the Market" readout: the member's estimated annual portfolio
/// return, colored and badged by whether it cleared the S&P 500, with the
/// benchmark spelled out and a link to the source report.
struct MarketMeter: View {
    let performance: MarketPerformance

    private var tint: Color { performance.beatsMarket ? .green : .red }

    /// e.g. "78.8%".
    private var returnText: String {
        String(format: "%.1f%%", performance.returnPercent)
    }

    /// e.g. "16.6%".
    private var benchmarkText: String {
        String(format: "%.1f%%", performance.benchmarkPercent)
    }

    /// Signed points above or below the benchmark, e.g. "+62.2".
    private var marginText: String {
        String(format: "%+.1f", performance.marginPercent)
    }

    /// A short line under the headline number saying whether this figure is the
    /// curated year-end snapshot or an in-app estimate, and how fresh it is.
    private var sourceCaption: String {
        switch performance.source {
        case .curatedSnapshot:
            return String(
                localized: "From Unusual Whales' \(String(performance.year)) report (as of \(MarketPerformanceService.curatedSnapshotAsOf))",
                comment: "Caption under the Beats the Market figure when it comes from the curated year-end trading report. First placeholder is the report year, second is a 'Month Year' snapshot date."
            )
        case .computedEstimate:
            return String(
                localized: "Estimated from disclosed trades",
                comment: "Caption under the Beats the Market figure when it's computed in-app from the member's own STOCK Act disclosure filings."
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(returnText)
                    .font(.title.bold())
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())

                Label(
                    performance.beatsMarket ? "Beat the market" : "Trailed the market",
                    systemImage: performance.beatsMarket ? "arrow.up.right" : "arrow.down.right"
                )
                .font(.caption.bold())
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(tint.opacity(0.15), in: .capsule)
            }

            Text(sourceCaption)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("\(marginText) pts vs. the S&P 500, which returned \(benchmarkText) in \(String(performance.year)).")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let url = performance.sourceURL {
                ContactRow(systemImage: "arrow.up.right.square", text: "Read the trading report", url: url)
            }

            Text("Estimated from the member's disclosed stock trades, whose amounts are reported as ranges — so this figure is approximate.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}

/// A single contact detail: an icon, a value, and — when the value is
/// actionable (a website, a phone number) — a tap target that opens it.
struct ContactRow: View {
    let systemImage: String
    let text: String
    /// When non-nil, the whole row becomes a link that opens this URL.
    let url: URL?

    var body: some View {
        if let url {
            Link(destination: url) {
                content(highlighted: true)
            }
            .buttonStyle(.plain)
        } else {
            content(highlighted: false)
        }
    }

    private func content(highlighted: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(highlighted ? Color.accentColor : .secondary)
                .frame(width: 20, alignment: .center)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(highlighted ? Color.accentColor : .primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A wrapping row of tappable capsules linking out to the member's social
/// accounts.
struct SocialLinksRow: View {
    let links: [SocialLink]

    var body: some View {
        WrappingHStack(spacing: 8, lineSpacing: 8) {
            ForEach(links) { link in
                if let url = link.url {
                    Link(destination: url) {
                        Label {
                            Text(link.platform.displayName)
                        } icon: {
                            Image(link.platform.iconName)
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 11, height: 11)
                        }
                        .font(.caption.bold())
                        .labelStyle(.titleAndIcon)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.quaternary.opacity(0.6), in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Lays child views out left-to-right, wrapping onto a new line when the next
/// child would overflow the available width — used for the social-link capsules.
struct WrappingHStack: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = layout(subviews: subviews, maxWidth: maxWidth)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let rows = layout(subviews: subviews, maxWidth: bounds.width)
        for placement in rows.placements {
            let position = CGPoint(x: bounds.minX + placement.x, y: bounds.minY + placement.y)
            subviews[placement.index].place(
                at: position,
                proposal: ProposedViewSize(placement.size)
            )
        }
    }

    /// Computes each subview's offset within a wrapping layout of the given
    /// width, along with the total size consumed.
    private func layout(
        subviews: Subviews,
        maxWidth: CGFloat
    ) -> (placements: [(index: Int, x: CGFloat, y: CGFloat, size: CGSize)], width: CGFloat, height: CGFloat) {
        var placements: [(index: Int, x: CGFloat, y: CGFloat, size: CGSize)] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            placements.append((index, x, y, size))
            x += size.width + spacing
            usedWidth = max(usedWidth, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }

        return (placements, usedWidth, y + rowHeight)
    }
}

struct FunderRow: View {
    let funder: Funder

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(funder.name)
                    .font(.subheadline)
                if !funder.category.isEmpty {
                    Text(funder.category)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(funder.amount, format: .currency(code: "USD").precision(.fractionLength(0)))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
