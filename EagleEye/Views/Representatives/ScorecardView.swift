//
//  ScorecardView.swift
//  EagleEye
//
//  "Your Scorecard" — the user's whole delegation side by side, each scored on
//  how often they voted the way the user would have (see `AlignmentCalculator`),
//  plus a share button that renders the same scores as an image card.
//  Reached from the card at the top of the Your Reps tab.
//

import SwiftUI

/// Navigation value for pushing the scorecard onto the Your Reps stack.
struct ScorecardDestination: Hashable {}

/// One delegation member with their score, as both the screen and the share
/// card consume it.
struct ScorecardEntry: Identifiable {
    let representative: Representative
    let score: AlignmentScore

    var id: UUID { representative.id }

    static func entries(for representatives: [Representative], stances: [StanceRecord]) -> [ScorecardEntry] {
        representatives.map {
            ScorecardEntry(representative: $0, score: AlignmentCalculator.score(for: $0, stances: stances))
        }
    }
}

// MARK: - Entry card (Your Reps tab)

/// The tappable summary at the top of the Your Reps list. Before the user has
/// taken a stance it explains the feature; afterwards it previews the rings.
struct ScorecardEntryCard: View {
    let entries: [ScorecardEntry]
    let stanceCount: Int

    /// Scales with Dynamic Type so the glyph never outgrows its circle.
    @ScaledMetric(relativeTo: .title2) private var iconDiameter: CGFloat = 44

    var body: some View {
        HStack(spacing: 14) {
            if stanceCount == 0 {
                Image(systemName: "person.fill.checkmark")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: iconDiameter, height: iconDiameter)
                    .background(.tint.opacity(0.12), in: .circle)
                    .accessibilityHidden(true)
            } else {
                HStack(spacing: 4) {
                    ForEach(entries.prefix(3)) { entry in
                        AlignmentRing(percent: entry.score.percent, diameter: 34, lineWidth: 4)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Your Scorecard")
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(14)
        .cardBackground()
        .contentShape(AppCard.shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private extension ScorecardEntryCard {
    var subtitle: String {
        switch stanceCount {
        case 0:
            String(localized: "See how often your representatives vote your way.", comment: "Subtitle of the scorecard card before the user has taken any stance.")
        case 1:
            String(localized: "Based on the 1 bill you've weighed in on.", comment: "Subtitle of the scorecard card when the user has marked exactly one bill Support or Oppose.")
        default:
            String(localized: "Based on \(stanceCount) bills you've weighed in on.", comment: "Subtitle of the scorecard card. Placeholder is how many bills (2 or more) the user has marked Support or Oppose.")
        }
    }
}

// MARK: - Full screen

struct ScorecardView: View {
    let representatives: [Representative]

    @Environment(StancesStore.self) private var stancesStore
    @Environment(\.displayScale) private var displayScale

    /// The rendered share image, rebuilt whenever the scores change.
    @State private var shareImage: Image?

    private var entries: [ScorecardEntry] {
        ScorecardEntry.entries(for: representatives, stances: stancesStore.sortedRecords)
    }

    private var supportCount: Int { stancesStore.records.values.filter { $0.stance == .support }.count }
    private var opposeCount: Int { stancesStore.records.count - supportCount }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if stancesStore.records.isEmpty {
                    emptyState
                } else {
                    stanceSummary

                    VStack(spacing: 12) {
                        ForEach(entries) { entry in
                            NavigationLink(value: entry.representative) {
                                ScorecardRow(entry: entry)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("Scores compare your Support / Oppose stances with each member's votes on final passage of the same bills. Votes of Present and missed votes aren't counted either way.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                // Comparing members doesn't depend on the user's stances, so
                // it's offered in the empty state too.
                if representatives.count >= 2 {
                    NavigationLink(value: CompareDestination()) {
                        Label("Compare Members", systemImage: "person.2")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
            .readableContentWidth()
        }
        .navigationTitle("Your Scorecard")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let shareImage, !stancesStore.records.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(
                        item: shareImage,
                        preview: SharePreview(Text("My Politica Scorecard"), image: shareImage)
                    )
                }
            }
        }
        .task(id: shareSignature) { await renderShareImage() }
    }

    /// Changes whenever anything the share card shows changes.
    private var shareSignature: String {
        entries.map { "\($0.representative.id)|\($0.score.agreed)|\($0.score.decided)" }.joined(separator: ",")
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Scores Yet", systemImage: "person.fill.checkmark")
        } description: {
            Text("Open any bill and mark it Support or Oppose. Once your representatives have voted on it, their scores appear here.")
        }
        .padding(.top, 40)
    }

    private var stanceSummary: some View {
        HStack(spacing: 12) {
            summaryTile(value: stancesStore.records.count, label: String(localized: "Stances", comment: "Scorecard tile label: how many bills the user has marked Support or Oppose."), systemImage: "hand.raised", tint: .accentColor)
            summaryTile(value: supportCount, label: BillStance.support.localizedName, systemImage: "hand.thumbsup.fill", tint: .green)
            summaryTile(value: opposeCount, label: BillStance.oppose.localizedName, systemImage: "hand.thumbsdown.fill", tint: .red)
        }
    }

    private func summaryTile(value: Int, label: String, systemImage: String, tint: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(value, format: .number)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .cardBackground()
        .accessibilityElement(children: .combine)
    }

    /// Portraits load asynchronously in the app, but `ImageRenderer` draws one
    /// synchronous frame — so they're fetched up front and handed to the card.
    @MainActor
    private func renderShareImage() async {
        var portraits: [UUID: UIImage] = [:]
        for entry in entries {
            if let url = entry.representative.portraitURL,
               let image = await ImageCache.shared.image(for: url) {
                portraits[entry.representative.id] = image
            }
        }
        let renderer = ImageRenderer(content: ScorecardShareCard(entries: entries, portraits: portraits))
        renderer.scale = displayScale
        shareImage = renderer.uiImage.map(Image.init(uiImage:))
    }
}

/// One member on the scorecard screen.
private struct ScorecardRow: View {
    let entry: ScorecardEntry

    var body: some View {
        HStack(spacing: 14) {
            RepresentativePortrait(representative: entry.representative, size: 56)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.representative.name)
                    .font(.headline)
                Text(entry.representative.roleDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            AlignmentRing(percent: entry.score.percent, diameter: 56, lineWidth: 6)
        }
        .padding(14)
        .cardBackground()
        .contentShape(AppCard.shape)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        guard entry.score.decided > 0 else {
            if entry.representative.voteLoadFailure != nil, entry.representative.keyVotes.isEmpty {
                return String(localized: "Votes couldn't be loaded", comment: "Scorecard row caption when the member's votes couldn't be loaded (e.g. Senate.gov refused the request), so there's nothing to compare.")
            }
            return String(localized: "No comparable votes yet", comment: "Scorecard row caption when none of the user's stances overlap with this member's votes.")
        }
        return String(localized: "Agreed on \(entry.score.agreed) of \(entry.score.decided)", comment: "Scorecard row caption. First number is votes matching the user's stance, second is comparable votes.")
    }
}

// MARK: - Share card

/// The image handed to the share sheet. Fixed size and explicit colors — it's
/// rendered off-screen, so it can't lean on the environment's color scheme.
struct ScorecardShareCard: View {
    let entries: [ScorecardEntry]
    let portraits: [UUID: UIImage]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("How my representatives vote")
                    .font(.system(size: 26, weight: .bold, design: .serif))
                Text("compared with where I stand")
                    .font(.system(size: 17, weight: .medium))
                    .opacity(0.85)
            }
            .foregroundStyle(.white)

            VStack(spacing: 10) {
                ForEach(entries) { entry in
                    HStack(spacing: 12) {
                        portrait(for: entry.representative)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.representative.name)
                                .font(.system(size: 17, weight: .semibold))
                            Text(entry.representative.roleDescription)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        AlignmentRing(percent: entry.score.percent, diameter: 50, lineWidth: 6)
                    }
                    .padding(12)
                    .background(.white, in: .rect(cornerRadius: 14))
                }
            }
            .foregroundStyle(.black)

            HStack {
                Text("Politica")
                    .font(.system(size: 18, weight: .bold, design: .serif))
                Spacer()
                Text("Track Congress. Know your reps.")
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.85)
            }
            .foregroundStyle(.white)
        }
        .padding(22)
        .frame(width: 390)
        .background(
            LinearGradient(
                colors: [
                    Color(hue: 207 / 360.0, saturation: 1.0, brightness: 0.9),
                    Color(hue: 213 / 360.0, saturation: 1.0, brightness: 0.3),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder
    private func portrait(for representative: Representative) -> some View {
        if let image = portraits[representative.id] {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 46, height: 46)
                .clipShape(.circle)
        } else {
            Text(representative.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined())
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(representative.party.color.gradient, in: .circle)
        }
    }
}

#if DEBUG
#Preview("Share card") {
    ScorecardShareCard(
        entries: ScorecardEntry.entries(for: SampleData.representatives, stances: []),
        portraits: [:]
    )
}
#endif
