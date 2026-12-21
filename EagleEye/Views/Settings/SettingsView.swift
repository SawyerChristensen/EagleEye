//
//  SettingsView.swift
//  EagleEye
//
//  The in-app Settings / About screen, presented as a sheet from a toolbar
//  button on the "Your Reps" tab. Holds the app version, the Politica+
//  purchase status plus a restore path
//  that works outside the paywall (App Store Guideline 3.1.1), a support
//  contact link, and a "Data Sources & Attributions" section carrying every
//  third-party data provider's required attribution / disclaimer text.
//
//  Politica+ is a one-time purchase, so this screen has nothing to manage —
//  no plan, no renewal date, no "Manage Subscription" path to Apple's sheet.
//  The subscription-era versions of those are kept in
//  `// SUBSCRIPTION (DORMANT)` blocks; see the header of `PoliticaPlusStore`.
//

import StoreKit
import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    let politicaPlusStore: PoliticaPlusStore

    @Environment(\.dismiss) private var dismiss
    @State private var isRestoring = false
    /// Mirrors the notification switches so a toggle redraws immediately;
    /// `NotificationCategory` (UserDefaults) stays the source of truth.
    @State private var notificationToggles: [NotificationCategory: Bool] = [:]

    // SUBSCRIPTION (DORMANT):
    // @State private var isShowingManageSubscriptions = false

    /// Where "Contact Support" opens a pre-addressed email. Swap for the
    /// project's real support inbox if one is set up.
    private let supportEmail = "schr5498@gmail.com"

    // SUBSCRIPTION (DORMANT) — the plan and renewal lines. A one-time
    // purchase has neither. See the file header.
    //
    // /// Which plan is paying, for the status row.
    // private var subscriptionPlanName: LocalizedStringKey {
    //     switch politicaPlusStore.activePlan {
    //     case .monthly: return "Monthly"
    //     case .annual: return "Annual"
    //     case nil: return "Active"
    //     }
    // }
    //
    // /// Renewal or expiry line. `willAutoRenew` is the difference between a
    // /// subscription that continues and one already cancelled but still
    // /// inside its paid period.
    // private var renewalDetail: LocalizedStringKey? {
    //     guard let expirationDate = politicaPlusStore.expirationDate else { return nil }
    //     let date = expirationDate.formatted(date: .abbreviated, time: .omitted)
    //     return politicaPlusStore.willAutoRenew ? "Renews \(date)" : "Ends \(date)"
    // }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AppIconView(side: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(appName)
                                .font(.headline)
                            Text(versionString)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                } header: {
                    Text("About")
                }

                Section {
                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("No accounts, no analytics — everything stays on your device.")
                }

                if PoliticaPlusStore.isOffered {
                    Section {
                        if politicaPlusStore.isUnlocked {
                            HStack {
                                Label {
                                    Text("Politica+")
                                } icon: {
                                    Image(systemName: "checkmark.seal.fill")
                                        .foregroundStyle(.green)
                                }
                                Spacer()
                                Text("Unlocked")
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        } else {
                            HStack {
                                Label("Politica+", systemImage: "seal")
                                Spacer()
                                Text("Not purchased")
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }

                        // SUBSCRIPTION (DORMANT) — Apple's own management sheet.
                        // Guideline 3.1.2 expects a path to it from inside the
                        // app, but only for a subscription; a non-consumable has
                        // nothing to cancel and the sheet would open empty.
                        //
                        // if politicaPlusStore.activePlan != nil {
                        //     Button("Manage Subscription") {
                        //         isShowingManageSubscriptions = true
                        //     }
                        // }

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

                        #if DEBUG
                        // Not compiled into Release. Lets a debug build be viewed
                        // as a non-purchaser sees it without editing code and
                        // rebuilding — see `PoliticaPlusStore.debugUnlocksEverything`.
                        Toggle(
                            "Debug: unlock everything",
                            isOn: Binding(
                                get: { politicaPlusStore.debugUnlocksEverything },
                                set: { politicaPlusStore.setDebugUnlocksEverything($0) }
                            )
                        )
                        #endif
                    } header: {
                        Text("Politica+")
                    } footer: {
                        Text("Already bought Politica+? Restore it here after reinstalling or on a new device.")
                    }
                }

                Section {
                    ForEach(NotificationCategory.allCases) { category in
                        Toggle(isOn: Binding(
                            get: { notificationToggles[category] ?? category.isEnabled() },
                            set: { enabled in
                                notificationToggles[category] = enabled
                                category.setEnabled(enabled)
                                if enabled { Task { await LocalNotifications.ensureAuthorized() } }
                                // Start from now, not from whenever it was switched off.
                                if category == .representativeVotes, enabled { RepVoteNotifier.resetBaseline() }
                                // Switching the recap off should cancel the one
                                // already queued, not just future ones.
                                if category == .weeklyRecap, !enabled {
                                    UNUserNotificationCenter.current()
                                        .removePendingNotificationRequests(withIdentifiers: [WeeklyRecap.notificationIdentifier])
                                }
                            }
                        )) {
                            Label(category.settingsTitle, systemImage: category.systemImage)
                        }
                    }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("Alerts are created on this device when the app refreshes in the background. Nothing about you is sent anywhere.")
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

                Section {
                    ForEach(Self.dataSources) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(source.name)
                                    .font(.subheadline.weight(.semibold))
                                Text(source.attribution)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)

                            if let url = source.url {
                                Link("Website", destination: url)
                                    .font(.footnote)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("Data Sources & Attributions")
                } footer: {
                    Text("Politica is not affiliated with, endorsed by, or certified by any of these providers.")
                }
            }
            .navigationTitle("Settings")
            // SUBSCRIPTION (DORMANT):
            // .manageSubscriptionsSheet(isPresented: $isShowingManageSubscriptions)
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

    // MARK: - Data sources

    /// One third-party data provider the app pulls from, with the exact
    /// attribution / disclaimer text that provider's published terms require.
    /// `name` / `attribution` are `LocalizedStringResource` (not `String`) so the
    /// static array's literals reach the String Catalog — `Text(String)` renders
    /// verbatim and never localizes. The catalog comments flag which providers
    /// mandate their wording verbatim (Census Bureau, Open Parliament Licence,
    /// OGL, CC BY) so translators leave those strings in English.
    private struct DataSource: Identifiable {
        let id = UUID()
        let name: LocalizedStringResource
        let attribution: LocalizedStringResource
        let url: URL?
    }

    /// Every external data provider the app consumes, in roughly the order a
    /// user encounters the data (home/reps feed → financials → map/world).
    /// Attribution strings are sourced verbatim (or as near as fits) from each
    /// provider's licence / terms of use.
    private static let dataSources: [DataSource] = [
        DataSource(
            name: LocalizedStringResource(
                "Congress.gov / Library of Congress",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "U.S. federal bill, member, and roll-call vote data from the Congress.gov API, a service of the Library of Congress. Congress.gov data is a work of the U.S. Government and is in the public domain.",
                comment: "Data Sources & Attributions row: attribution text for Congress.gov / Library of Congress."
            ),
            url: URL(string: "https://www.congress.gov/help/using-data-offsite")
        ),
        DataSource(
            name: LocalizedStringResource(
                "U.S. Senate (senate.gov)",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "Senate roll-call votes, the Senate's floor schedule, and senators' financial disclosures, from the public records the U.S. Senate publishes on senate.gov. Congress.gov's roll-call votes cover only the House.",
                comment: "Data Sources & Attributions row: attribution text for the U.S. Senate (senate.gov)."
            ),
            url: URL(string: "https://www.senate.gov/legislative/votes_new.htm")
        ),
        DataSource(
            name: LocalizedStringResource(
                "LegiScan",
                comment: "Data Sources & Attributions row: provider name (proper noun — leave as-is)."
            ),
            attribution: LocalizedStringResource(
                "State legislature roster and bill data provided by LegiScan (legiscan.com) under the LegiScan Public Data License. LegiScan is not affiliated with, and does not endorse, this application.",
                comment: "Data Sources & Attributions row: attribution text for LegiScan."
            ),
            url: URL(string: "https://legiscan.com/fair-use")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Federal Election Commission (OpenFEC)",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "Campaign finance data from the OpenFEC API, provided by the U.S. Federal Election Commission. FEC data is in the public domain; the FEC does not endorse or certify this application.",
                comment: "Data Sources & Attributions row: attribution text for the Federal Election Commission (OpenFEC)."
            ),
            url: URL(string: "https://api.open.fec.gov/developers/")
        ),
        DataSource(
            name: LocalizedStringResource(
                "U.S. Census Bureau",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "This product uses the Census Bureau Data API but is not endorsed or certified by the Census Bureau.",
                comment: "Data Sources & Attributions row: attribution text for the U.S. Census Bureau. MANDATED VERBATIM by the Census Bureau's API terms of service — do not translate or reword."
            ),
            url: URL(string: "https://www.census.gov/data/developers/about/terms-of-service.html")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Yahoo Finance",
                comment: "Data Sources & Attributions row: provider name (proper noun — leave as-is)."
            ),
            attribution: LocalizedStringResource(
                "Historical stock closing prices sourced from Yahoo Finance. \u{201C}Yahoo\u{201D} and \u{201C}Yahoo Finance\u{201D} are trademarks of Yahoo Inc.; this application is not affiliated with or endorsed by Yahoo.",
                comment: "Data Sources & Attributions row: attribution text for Yahoo Finance."
            ),
            url: URL(string: "https://finance.yahoo.com")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Natural Earth",
                comment: "Data Sources & Attributions row: provider name (proper noun — leave as-is)."
            ),
            attribution: LocalizedStringResource(
                "World country outlines and disputed-boundary lines from Natural Earth (naturalearthdata.com), a free, public-domain map dataset.",
                comment: "Data Sources & Attributions row: attribution text for Natural Earth."
            ),
            url: URL(string: "https://www.naturalearthdata.com/about/terms-of-use/")
        ),
        DataSource(
            name: LocalizedStringResource(
                "UK Parliament",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "Contains Parliamentary information licensed under the Open Parliament Licence v3.0.",
                comment: "Data Sources & Attributions row: attribution text for UK Parliament. MANDATED VERBATIM by the Open Parliament Licence v3.0 — do not translate or reword."
            ),
            url: URL(string: "https://www.parliament.uk/site-information/copyright-parliament/open-parliament-licence/")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Office for National Statistics",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "Westminster parliamentary constituency boundaries contain National Statistics data \u{00A9} Crown copyright and database right 2024 and Ordnance Survey data \u{00A9} Crown copyright and database right 2024, licensed under the Open Government Licence v3.0.",
                comment: "Data Sources & Attributions row: attribution text for the Office for National Statistics. MANDATED VERBATIM by the Open Government Licence v3.0 — do not translate or reword."
            ),
            url: URL(string: "https://www.ons.gov.uk/methodology/geography/licences")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Parliament of Canada",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "Canadian federal bill, member, and vote data from LEGISinfo and the House of Commons (parl.ca, ourcommons.ca), reproduced under the Open Government Licence \u{2013} Canada.",
                comment: "Data Sources & Attributions row: attribution text for the Parliament of Canada. The 'Open Government Licence – Canada' clause is mandated verbatim — do not reword it."
            ),
            url: URL(string: "https://open.canada.ca/en/open-government-licence-canada")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Elections Canada",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "Federal electoral district (riding) boundaries \u{00A9} Elections Canada, used under the Elections Canada Open Data terms of use. Elections Canada does not endorse this application.",
                comment: "Data Sources & Attributions row: attribution text for Elections Canada."
            ),
            url: URL(string: "https://www.elections.ca/content.aspx?section=abo&dir=terms&document=index&lang=e")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Houses of the Oireachtas",
                comment: "Data Sources & Attributions row: provider name."
            ),
            attribution: LocalizedStringResource(
                "Irish member, bill, and division data from the Oireachtas Open Data API (api.oireachtas.ie), licensed under a Creative Commons Attribution 4.0 International (CC BY 4.0) licence.",
                comment: "Data Sources & Attributions row: attribution text for the Houses of the Oireachtas. The 'Creative Commons Attribution 4.0 International (CC BY 4.0)' clause is mandated verbatim — do not reword it."
            ),
            url: URL(string: "https://api.oireachtas.ie")
        ),
        DataSource(
            name: LocalizedStringResource(
                "Tailte \u{00C9}ireann",
                comment: "Data Sources & Attributions row: provider name (proper noun — leave as-is)."
            ),
            attribution: LocalizedStringResource(
                "D\u{00E1}il constituency boundaries \u{00A9} Tailte \u{00C9}ireann, published via data.gov.ie under a Creative Commons Attribution 4.0 International (CC BY 4.0) licence.",
                comment: "Data Sources & Attributions row: attribution text for Tailte \u{00C9}ireann. The 'Creative Commons Attribution 4.0 International (CC BY 4.0)' clause is mandated verbatim — do not reword it."
            ),
            url: URL(string: "https://data.gov.ie")
        )
    ]
}

/// The app's own icon, as the system renders it on the Home Screen, for the
/// Settings header. Falls back to the Capitol mark on the brand blue if the
/// icon can't be read from the bundle (it always can in a shipping build).
private struct AppIconView: View {
    let side: CGFloat

    var body: some View {
        Group {
            if let icon = UIImage(named: "AppIcon") {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(red: 0.07, green: 0.24, blue: 0.48)
                    Image("CongressIconExtended")
                        .resizable()
                        .scaledToFit()
                        .padding(side * 0.12)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    SettingsView(politicaPlusStore: PoliticaPlusStore())
}
#endif
