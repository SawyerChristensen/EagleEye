//
//  WhatsNewView.swift
//  EagleEye
//
//  A one-time sheet that introduces a release's headline features to people who
//  already use the app. Brand-new users don't see it — the onboarding is their
//  introduction — and nobody sees the same edition twice.
//
//  To announce a future release: bump `WhatsNew.edition` and edit `highlights`.
//

import SwiftUI

enum WhatsNew {
    /// Identifies this set of highlights. Anyone whose stored edition differs
    /// (and who isn't brand new) is shown the sheet once.
    static let edition = "2026.09-worth-paying-for"

    static let seenEditionKey = "whatsNew.seenEdition"

    struct Highlight: Identifiable {
        let systemImage: String
        let tint: Color
        let title: LocalizedStringKey
        let detail: LocalizedStringKey
        var id: String { systemImage }
    }

    static let highlights: [Highlight] = [
        Highlight(
            systemImage: "person.fill.checkmark", tint: .green,
            title: "Do your reps vote your way?",
            detail: "Mark any bill Support or Oppose and Politica scores each of your representatives against where you stand."
        ),
        Highlight(
            systemImage: "phone.bubble", tint: .blue,
            title: "Contact your reps in one tap",
            detail: "Every bill comes with a ready-to-read call script and your members' office numbers."
        ),
        Highlight(
            systemImage: "star.fill", tint: .yellow,
            title: "Follow the topics you care about",
            detail: "Filter the feed to your topics and get alerted when one of their bills passes."
        ),
        Highlight(
            systemImage: "clock.arrow.circlepath", tint: .orange,
            title: "The full story of every bill",
            detail: "Sponsors, cosponsors by party, a milestone timeline, and links to the full text and cost estimate."
        ),
        Highlight(
            systemImage: "magnifyingglass", tint: .purple,
            title: "Find and compare any member",
            detail: "Search all of Congress by name, state or party, and put two of your members side by side."
        ),
    ]

    /// Whether the sheet should be shown now. `hadCompletedOnboardingAtLaunch`
    /// distinguishes an existing user (show it) from someone installing fresh
    /// (don't — and mark it seen so it never pops up later either).
    static func shouldPresent(hadCompletedOnboardingAtLaunch: Bool, defaults: UserDefaults = .standard) -> Bool {
        guard defaults.string(forKey: seenEditionKey) != edition else { return false }
        if !hadCompletedOnboardingAtLaunch {
            markSeen(in: defaults)
            return false
        }
        return true
    }

    static func markSeen(in defaults: UserDefaults = .standard) {
        defaults.set(edition, forKey: seenEditionKey)
    }
}

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("What's New in Politica")
                        .font(.largeTitle.bold())
                        .fontDesign(.serif)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 36)
                        .accessibilityAddTraits(.isHeader)

                    VStack(alignment: .leading, spacing: 22) {
                        ForEach(WhatsNew.highlights) { highlight in
                            HStack(alignment: .top, spacing: 16) {
                                Image(systemName: highlight.systemImage)
                                    .font(.title2)
                                    .foregroundStyle(highlight.tint)
                                    .frame(width: 40)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(highlight.title)
                                        .font(.headline)
                                    Text(highlight.detail)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .readableContentWidth(520)
            }

            Button {
                dismiss()
            } label: {
                Text("Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
            .readableContentWidth(520)
        }
        // Recorded as soon as it's on screen, not on dismissal: someone who
        // force-quits with the sheet up has still seen it.
        .onAppear { WhatsNew.markSeen() }
    }
}

#if DEBUG
#Preview {
    WhatsNewView()
}
#endif
