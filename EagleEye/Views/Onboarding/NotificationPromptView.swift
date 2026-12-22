//
//  NotificationPromptView.swift
//  EagleEye
//
//  The screen that explains Politica's alerts just before iOS asks for
//  notification permission. iOS doesn't let an app word its own notification
//  prompt, so the reason has to come first, on a screen of ours. New-law
//  alerts are on by default, which is why the app asks up front instead of
//  waiting for the user to save a bill.
//

import SwiftUI

/// Shown while the user hasn't yet been asked about notifications: on first
/// launch between the welcome screen and the location step, and for someone
/// updating from a version that never asked, once, as the launch cover lifts.
/// Its only way out is the system prompt, so nobody sees it twice.
struct NotificationPromptView: View {
    /// DEBUG builds keep it away from people who already finished onboarding
    /// unless launched with `-DebugNotificationPrompt`: scripted simulator runs
    /// (`-KeepOnboardingState -hasCompletedOnboarding YES`) on a simulator that
    /// was never asked would otherwise find it over every screenshot.
    static func mayShow(toExistingUser isExistingUser: Bool) -> Bool {
        #if DEBUG
        if isExistingUser {
            return ProcessInfo.processInfo.arguments.contains("-DebugNotificationPrompt")
        }
        #endif
        return true
    }

    /// Shows the system permission prompt and returns once it's answered.
    let onContinue: () async -> Void

    /// True from the tap until the system prompt is answered, so a second tap
    /// can't stack another request behind it.
    @State private var isAsking = false

    var body: some View {
        // Laid out like `LocationPromptView`, on the same description line, so
        // the step from this screen to that one keeps the text in place.
        ZStack(alignment: Alignment(horizontal: .center, vertical: .promptDescription)) {
            Color.clear

            VStack(spacing: 24) {
                Image(systemName: "bell.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text("Know When Bills Become Law")
                        .font(.title.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)

                    Text("Politica sends you a notification whenever a bill in Congress becomes law. You can choose which alerts you get anytime in Settings.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .alignmentGuide(.promptDescription) { $0[VerticalAlignment.center] }
                }
                .padding(.horizontal)

                // One button, and it leads straight to the system prompt: Apple
                // asks that a screen shown before a permission request offer
                // no way around it.
                Button {
                    Task {
                        isAsking = true
                        await onContinue()
                    }
                } label: {
                    Text("Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isAsking)
                .padding(.horizontal, 32)
                // On iPad the button otherwise runs edge to edge.
                .readableContentWidth(480)
            }
        }
    }
}

#Preview {
    NotificationPromptView(onContinue: {})
}
