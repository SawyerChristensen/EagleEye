//
//  BillStanceCard.swift
//  EagleEye
//
//  The "Where do you stand?" card on a bill's detail screen. The user marks the
//  bill Support or Oppose; once they have — and the bill has a recorded roll
//  call — the card says how many of their own representatives voted their way.
//  Stances feed the alignment scores on each representative's profile.
//

import SwiftUI

struct BillStanceCard: View {
    let bill: Bill
    /// The user's representatives' votes on this bill, when a roll call was
    /// recorded. Empty while votes load or when there was no roll call.
    let userVotes: [MemberVote]

    @Environment(StancesStore.self) private var stancesStore

    private var stance: BillStance? { stancesStore.stance(for: bill) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Where do you stand?")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Your stance stays on this device. It's used to score how often your representatives vote your way.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                StanceButton(
                    title: BillStance.support.localizedName,
                    systemImage: "hand.thumbsup",
                    tint: .green,
                    isSelected: stance == .support
                ) { toggle(.support) }

                StanceButton(
                    title: BillStance.oppose.localizedName,
                    systemImage: "hand.thumbsdown",
                    tint: .red,
                    isSelected: stance == .oppose
                ) { toggle(.oppose) }
            }

            if let stance, let verdict = verdict(for: stance) {
                Label(verdict.text, systemImage: verdict.systemImage)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(verdict.color)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
        .animation(.snappy, value: stance)
    }

    private func toggle(_ newStance: BillStance) {
        let wasSelected = stance == newStance
        stancesStore.toggle(newStance, for: bill)
        if wasSelected { Haptics.selection() } else { Haptics.success() }
    }

    /// One line summing up how the user's representatives' votes compare with
    /// the stance just taken. `nil` when none of them took a side on this bill.
    private func verdict(for stance: BillStance) -> (text: String, systemImage: String, color: Color)? {
        let decided = userVotes.filter { $0.position == .yea || $0.position == .nay }
        guard !decided.isEmpty else { return nil }
        let agreeing = decided.filter { $0.position == stance.matchingPosition }.count

        if agreeing == decided.count {
            let text = decided.count == 1
                ? String(localized: "Your representative voted your way.", comment: "Shown on a bill after the user takes a stance, when their one representative who voted agreed with them.")
                : String(localized: "All \(decided.count) of your representatives voted your way.", comment: "Shown on a bill after the user takes a stance, when every one of their representatives who voted agreed with them.")
            return (text, "checkmark.circle.fill", .green)
        }
        if agreeing == 0 {
            let text = decided.count == 1
                ? String(localized: "Your representative voted against your stance.", comment: "Shown on a bill after the user takes a stance, when their one representative who voted disagreed with them.")
                : String(localized: "None of your \(decided.count) representatives voted your way.", comment: "Shown on a bill after the user takes a stance, when every one of their representatives who voted disagreed with them.")
            return (text, "xmark.circle.fill", .red)
        }
        return (
            String(localized: "\(agreeing) of your \(decided.count) representatives voted your way.", comment: "Shown on a bill after the user takes a stance. First number is how many representatives agreed, second is how many voted."),
            "circle.lefthalf.filled",
            .orange
        )
    }
}

/// One half of the Support / Oppose pair: outlined when idle, filled with its
/// tint once chosen.
private struct StanceButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: isSelected ? "\(systemImage).fill" : systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(isSelected ? .white : tint)
                .background(
                    isSelected ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)),
                    in: .rect(cornerRadius: 10)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview {
    BillStanceCard(bill: SampleData.bills[0], userVotes: [])
        .padding()
        .environment(StancesStore())
}
#endif
