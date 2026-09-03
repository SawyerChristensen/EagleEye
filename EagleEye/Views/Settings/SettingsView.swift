//
//  SettingsView.swift
//  EagleEye
//
//  The in-app Settings / About screen, presented as a sheet from a toolbar
//  button on the "Your Reps" tab. Holds the app version, an IAP restore path
//  that works outside the paywall (App Store Guideline 3.1.1), a support
//  contact link, and a "Data Sources & Attributions" section carrying every
//  third-party data provider's required attribution / disclaimer text.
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
    private struct DataSource: Identifiable {
        let id = UUID()
        let name: String
        let attribution: String
        let url: URL?
    }

    /// Every external data provider the app consumes, in roughly the order a
    /// user encounters the data (home/reps feed → financials → map/world).
    /// Attribution strings are sourced verbatim (or as near as fits) from each
    /// provider's licence / terms of use.
    private static let dataSources: [DataSource] = [
        DataSource(
            name: "Congress.gov / Library of Congress",
            attribution: "U.S. federal bill, member, and roll-call vote data from the Congress.gov API, a service of the Library of Congress. Congress.gov data is a work of the U.S. Government and is in the public domain.",
            url: URL(string: "https://www.congress.gov/help/using-data-offsite")
        ),
        DataSource(
            name: "LegiScan",
            attribution: "State legislature roster and bill data provided by LegiScan (legiscan.com) under the LegiScan Public Data License. LegiScan is not affiliated with, and does not endorse, this application.",
            url: URL(string: "https://legiscan.com/fair-use")
        ),
        DataSource(
            name: "Federal Election Commission (OpenFEC)",
            attribution: "Campaign finance data from the OpenFEC API, provided by the U.S. Federal Election Commission. FEC data is in the public domain; the FEC does not endorse or certify this application.",
            url: URL(string: "https://api.open.fec.gov/developers/")
        ),
        DataSource(
            name: "U.S. Census Bureau",
            attribution: "This product uses the Census Bureau Data API but is not endorsed or certified by the Census Bureau.",
            url: URL(string: "https://www.census.gov/data/developers/about/terms-of-service.html")
        ),
        DataSource(
            name: "Yahoo Finance",
            attribution: "Historical stock closing prices sourced from Yahoo Finance. \u{201C}Yahoo\u{201D} and \u{201C}Yahoo Finance\u{201D} are trademarks of Yahoo Inc.; this application is not affiliated with or endorsed by Yahoo.",
            url: URL(string: "https://finance.yahoo.com")
        ),
        DataSource(
            name: "Natural Earth",
            attribution: "World country outlines and disputed-boundary lines from Natural Earth (naturalearthdata.com), a free, public-domain map dataset.",
            url: URL(string: "https://www.naturalearthdata.com/about/terms-of-use/")
        ),
        DataSource(
            name: "UK Parliament",
            attribution: "Contains Parliamentary information licensed under the Open Parliament Licence v3.0.",
            url: URL(string: "https://www.parliament.uk/site-information/copyright-parliament/open-parliament-licence/")
        ),
        DataSource(
            name: "Office for National Statistics",
            attribution: "Westminster parliamentary constituency boundaries contain National Statistics data \u{00A9} Crown copyright and database right 2024 and Ordnance Survey data \u{00A9} Crown copyright and database right 2024, licensed under the Open Government Licence v3.0.",
            url: URL(string: "https://www.ons.gov.uk/methodology/geography/licences")
        ),
        DataSource(
            name: "Parliament of Canada",
            attribution: "Canadian federal bill, member, and vote data from LEGISinfo and the House of Commons (parl.ca, ourcommons.ca), reproduced under the Open Government Licence \u{2013} Canada.",
            url: URL(string: "https://open.canada.ca/en/open-government-licence-canada")
        ),
        DataSource(
            name: "Elections Canada",
            attribution: "Federal electoral district (riding) boundaries \u{00A9} Elections Canada, used under the Elections Canada Open Data terms of use. Elections Canada does not endorse this application.",
            url: URL(string: "https://www.elections.ca/content.aspx?section=abo&dir=terms&document=index&lang=e")
        ),
        DataSource(
            name: "Houses of the Oireachtas",
            attribution: "Irish member, bill, and division data from the Oireachtas Open Data API (api.oireachtas.ie), licensed under a Creative Commons Attribution 4.0 International (CC BY 4.0) licence.",
            url: URL(string: "https://api.oireachtas.ie")
        ),
        DataSource(
            name: "Tailte \u{00C9}ireann",
            attribution: "D\u{00E1}il constituency boundaries \u{00A9} Tailte \u{00C9}ireann, published via data.gov.ie under a Creative Commons Attribution 4.0 International (CC BY 4.0) licence.",
            url: URL(string: "https://data.gov.ie")
        )
    ]
}

#if DEBUG
#Preview {
    SettingsView(politicaPlusStore: PoliticaPlusStore())
}
#endif
