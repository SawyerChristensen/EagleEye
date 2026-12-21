//
//  PrivacyPolicyView.swift
//  EagleEye
//
//  A bundled, network-free privacy disclosure reached from `SettingsView`.
//  Everything it states is verifiable from the app's own code: there are no
//  accounts, no analytics, and no tracking SDKs (see `PrivacyInfo.xcprivacy`);
//  every cache, bookmark, and the Politica+ entitlement is stored only in
//  on-device `UserDefaults`; and the only personal data that ever leaves the
//  device is a home ZIP / coarse coordinate sent to the government lookup APIs
//  listed in Settings › "Data Sources & Attributions" to resolve which
//  representatives serve that location.
//
//  A hosted copy of this same text still needs to be stood up by a human so
//  `PoliticaPlusPaywallView.privacyPolicyURL` can point at a real URL; the App
//  Store metadata privacy-policy field needs the same. This screen is the
//  canonical source — keep the hosted copy in sync with it.
//

import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        Form {
            Section {
                row(
                    "Politica has no user accounts and no login. It does not use analytics, advertising, attribution, or crash-reporting services, and no such third-party SDKs are linked into the app.",
                    "Nothing you do in the app is profiled, and nothing is used to track you across other apps or websites."
                )
            } header: {
                header("Overview")
            }

            Section {
                row(
                    "Your bookmarked and saved bills, every downloaded cache (representatives, bills, district demographics, historical prices, map boundaries), and your saved preferences (such as the home-feed topic filter) are stored only on this device, in the app's local storage.",
                    "This data is never uploaded to a Politica server — there is no Politica server. It is removed if you delete the app."
                )
            } header: {
                header("What Stays on Your Device")
            }

            Section {
                row(
                    "When you allow location access, or type a ZIP code, Politica uses it for one purpose: to work out which U.S. congressional district and state you are in so it can show your representatives.",
                    "A typed ZIP code is resolved to an approximate coordinate by Apple's geocoder. That coordinate is then sent to the U.S. Census Bureau geocoder to look up the district. Your location is not stored after that lookup and is not linked to any identity."
                )
            } header: {
                header("Location & ZIP Code")
            }

            Section {
                outboundRow(
                    "U.S. Census Bureau geocoder",
                    "An approximate latitude/longitude (or a ZIP-derived coordinate) to resolve a congressional district. No name or identifier is sent."
                )
                outboundRow(
                    "Congress.gov, LegiScan, OpenFEC",
                    "Public bill, member, vote, and campaign-finance identifiers (e.g. a bill number, a member ID, a state and session) plus a shared API key. No data about you is included."
                )
                outboundRow(
                    "UK Parliament, Parliament of Canada, Oireachtas, Australian Parliament APIs",
                    "Public bill and member identifiers for the legislature you are browsing. No data about you is included."
                )
                outboundRow(
                    "Yahoo Finance",
                    "A stock ticker symbol and a date range, used to compute a member's disclosed-trade performance. No data about you is included."
                )
                if PoliticaPlusStore.isOffered {
                    outboundRow(
                        "Apple (StoreKit)",
                        "Politica+ is a one-time purchase processed entirely by Apple. Politica never sees your Apple ID or payment details — only whether the purchase is active on this device."
                    )
                }
            } header: {
                header("What Each Request Sends")
            } footer: {
                Text("World map outlines and disputed-boundary lines are bundled with the app and require no network request.")
            }

            Section {
                Text("Every external data provider Politica reads from, along with its required attribution, is listed in Settings › \u{201C}Data Sources & Attributions.\u{201D} Requests to those providers are made directly from your device over HTTPS.")
            } header: {
                header("Third-Party Data Providers")
            }

            Section {
                row(
                    "Politica does not knowingly collect any personal information from anyone, including children under 13.",
                    "Because there are no accounts and no analytics, the app has no personal information to collect."
                )
                Text("If this policy changes, the updated text will ship in an app update and be reflected on this screen. Questions can be sent to schr5498@gmail.com.")
            } header: {
                header("Children's Privacy & Changes")
            }
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Row builders

    private func header(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .accessibilityAddTraits(.isHeader)
    }

    /// A statement paragraph plus a secondary clarifying line, read as one
    /// VoiceOver stop (matching the row-combining convention from the earlier
    /// accessibility audits).
    private func row(_ statement: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(statement)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// A provider name plus the data an outbound call to it carries.
    private func outboundRow(_ name: LocalizedStringKey, _ sends: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(.subheadline.weight(.semibold))
            Text(sends)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        PrivacyPolicyView()
    }
}
#endif
