//
//  ContactRepsSheet.swift
//  EagleEye
//
//  "Contact Your Representatives" — opened from a bill's detail screen. Lists
//  the user's own members of Congress with one-tap call / website buttons and
//  a ready-to-read script (see `ContactScript`) that reflects the stance the
//  user took on the bill and whether that member still has a vote ahead.
//

import SwiftUI
import UIKit

struct ContactRepsSheet: View {
    let bill: Bill
    let representatives: [Representative]

    @Environment(\.dismiss) private var dismiss
    @Environment(StancesStore.self) private var stancesStore

    /// Remembered between calls so the script is ready to read next time. Both
    /// stay on the device — they only ever appear in the script text below.
    @AppStorage("contactScript.callerName") private var callerName = ""
    @AppStorage("contactScript.callerPlace") private var callerPlace = ""

    /// Members whose chamber holds the bill right now lead the list.
    private var orderedRepresentatives: [Representative] {
        representatives.enumerated().sorted { lhs, rhs in
            let lhsNext = ContactScript.isUpNext(lhs.element, on: bill)
            let rhsNext = ContactScript.isUpNext(rhs.element, on: bill)
            return lhsNext == rhsNext ? lhs.offset < rhs.offset : lhsNext
        }.map(\.element)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

                    callerFields

                    ForEach(orderedRepresentatives) { representative in
                        ContactRepCard(
                            representative: representative,
                            isUpNext: ContactScript.isUpNext(representative, on: bill),
                            script: ContactScript.script(
                                bill: bill,
                                representative: representative,
                                stance: stancesStore.stance(for: bill),
                                callerName: callerName,
                                callerPlace: callerPlace
                            )
                        )
                    }

                    Text("Calls are the most effective way to reach an office. A staff member will usually answer and note your position — it takes about a minute.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .readableContentWidth()
            }
            .navigationTitle("Contact Your Reps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(bill.displayName)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            if let code = bill.displayCode {
                Text(verbatim: "\(code) · \(bill.shareStatusLine)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var callerFields: some View {
        VStack(spacing: 0) {
            TextField("Your name", text: $callerName)
                .textContentType(.name)
                .padding(.vertical, 10)
            Divider()
            TextField("Your city or ZIP code", text: $callerPlace)
                .textContentType(.addressCity)
                .padding(.vertical, 10)
        }
        .padding(.horizontal)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
    }
}

/// One member: who they are, the script to read, and the ways to reach them.
private struct ContactRepCard: View {
    let representative: Representative
    let isUpNext: Bool
    let script: String

    @State private var didCopy = false

    private var phoneURL: URL? { ContactScript.phoneURL(for: representative.contact?.phone) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                RepresentativePortrait(representative: representative, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(representative.name)
                        .font(.headline)
                    Text(representative.roleDescription)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if isUpNext {
                    Text("Votes next")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.orange.opacity(0.15), in: .capsule)
                }
            }
            .accessibilityElement(children: .combine)

            Text(script)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.background, in: .rect(cornerRadius: 10))

            HStack(spacing: 8) {
                if let phoneURL, let phone = representative.contact?.phone {
                    Link(destination: phoneURL) {
                        Label(phone, systemImage: "phone.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Call \(representative.name)")
                }

                Button {
                    UIPasteboard.general.string = script
                    Haptics.success()
                    didCopy = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        didCopy = false
                    }
                } label: {
                    Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: phoneURL == nil ? .infinity : nil)
                }
                .buttonStyle(.bordered)

                if let website = representative.contact?.website {
                    Link(destination: website) {
                        Label("Website", systemImage: "safari")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Open \(representative.name)'s website")
                }
            }
            .font(.subheadline.weight(.semibold))

            if phoneURL == nil {
                Text("No office phone number on file for this member.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
    }
}

#if DEBUG
#Preview {
    ContactRepsSheet(bill: SampleData.bills[0], representatives: SampleData.representatives)
        .environment(StancesStore())
}
#endif
