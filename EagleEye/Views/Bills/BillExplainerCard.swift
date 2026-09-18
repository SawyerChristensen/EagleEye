//
//  BillExplainerCard.swift
//  EagleEye
//
//  The "Explain in Plain English" card on a bill's detail screen, backed by
//  the on-device model in `BillExplainer`. Renders nothing at all where the
//  model isn't available, so older devices just see the summary as before.
//

import SwiftUI

struct BillExplainerCard: View {
    let bill: Bill

    private enum LoadState: Equatable {
        case idle
        case generating
        case loaded(BillExplanation)
        case failed
    }

    @State private var state: LoadState = .idle

    var body: some View {
        if BillExplainer.isAvailable, BillExplainer.canExplain(bill) {
            card
                .task(id: bill.stableKey) {
                    // Show a previously generated explainer straight away.
                    if case .idle = state, let cached = BillExplanationCache.explanation(for: bill) {
                        state = .loaded(cached)
                    }
                }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch state {
            case .idle:
                Button(action: generate) {
                    HStack {
                        Label("Explain in Plain English", systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
            case .generating:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading the summary…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            case .loaded(let explanation):
                content(explanation)
            case .failed:
                VStack(alignment: .leading, spacing: 8) {
                    Text("Couldn't generate an explanation for this bill.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Try Again", action: generate)
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.tint.opacity(0.08), in: .rect(cornerRadius: 14))
        .animation(.snappy, value: state)
    }

    private func content(_ explanation: BillExplanation) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("In Plain English", systemImage: "sparkles")
                .font(.headline)
                .foregroundStyle(.tint)
                .accessibilityAddTraits(.isHeader)

            Text(explanation.inShort)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            if !explanation.keyPoints.isEmpty {
                bulletList(title: "Key Points", items: explanation.keyPoints)
            }
            if !explanation.whoItAffects.isEmpty {
                bulletList(title: "Who It Affects", items: explanation.whoItAffects)
            }

            Text("Generated on this device from the official summary below. It can make mistakes — the summary is the authoritative text.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bulletList(title: LocalizedStringKey, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "•")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(item)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func generate() {
        state = .generating
        Haptics.selection()
        Task {
            do {
                state = .loaded(try await BillExplainer.explain(bill))
            } catch {
                #if DEBUG
                print("BillExplainer failed for \(bill.stableKey ?? bill.title): \(error)")
                #endif
                state = .failed
            }
        }
    }
}
