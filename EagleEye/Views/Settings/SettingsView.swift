//
//  SettingsView.swift
//  EagleEye
//
//  The in-app Settings / About screen, presented as a sheet from a toolbar
//  button on the "Your Reps" tab. Holds the app version, an IAP restore path
//  that works outside the paywall (App Store Guideline 3.1.1), and a support
//  contact link. Later to-do items add a "Data Sources & Attributions"
//  section here.
//

import SwiftUI

struct SettingsView: View {
    let politicaPlusStore: PoliticaPlusStore

    @Environment(\.dismiss) private var dismiss
    @State private var isRestoring = false

    /// Where "Contact Support" opens a pre-addressed email. Swap for the
    /// project's real support inbox if one is set up.
    private let supportEmail = "schr5498@gmail.com"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Name", value: appName)
                    LabeledContent("Version", value: versionString)
                } header: {
                    Text("About")
                }

                Section {
                    Button {
                        Task {
                            isRestoring = true
                            await politicaPlusStore.restorePurchases()
                            isRestoring = false
                        }
                    } label: {
                        HStack {
                            Text("Restore Purchases")
                            if isRestoring {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isRestoring)
                } header: {
                    Text("Purchases")
                } footer: {
                    Text("Already bought Politica+? Restore it here after reinstalling or on a new device.")
                }

                Section {
                    if let supportURL {
                        Link(destination: supportURL) {
                            Label("Contact Support", systemImage: "envelope")
                        }
                    }
                } header: {
                    Text("Support")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Bundle info

    private var appName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? "Politica"
    }

    /// e.g. "1.0 (1)" — the marketing version with the build number in parens.
    private var versionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(short) (\(build))"
    }

    private var supportURL: URL? {
        let subject = "Politica \(versionString) — Support"
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmail
        components.queryItems = [URLQueryItem(name: "subject", value: subject)]
        return components.url
    }
}

#if DEBUG
#Preview {
    SettingsView(politicaPlusStore: PoliticaPlusStore())
}
#endif
