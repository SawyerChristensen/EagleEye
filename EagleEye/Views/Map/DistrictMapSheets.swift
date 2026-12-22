//
//  DistrictMapSheets.swift
//  EagleEye
//
//  The sheets and floating overlays presented from the "Map" tab: the
//  district / state / country tap sheets and the ongoing-election banner and
//  detail sheet. Extracted from DistrictMapView.swift; presentation logic lives
//  with the map screen, these are the content it shows.
//

import SwiftUI

/// Renders one `"Name — Value"` entry (the format the city and university
/// directories produce) with the name and value pushed to opposite edges via a
/// `Spacer`, matching the demographics and industries rows. Entries without a
/// value separator render as a plain leading label.
@ViewBuilder
private func spacedStatRow(_ entry: String) -> some View {
    let parts = entry.components(separatedBy: " — ")
    HStack {
        Text(parts[0])
        if parts.count > 1 {
            Spacer()
            Text(parts.dropFirst().joined(separator: " — "))
        }
    }
    .font(.subheadline)
    .foregroundStyle(.secondary)
    .accessibilityElement(children: .combine)
}

/// The sheet shown when a district is tapped: its name beside a copy of its
/// outline, with the district's representative underneath.
struct DistrictDetailSheet: View {
    let boundary: MapBoundary
    let color: Color
    let representative: Representative?
    let populationDirectory: DistrictPopulationDirectory
    let demographicsDirectory: DistrictDemographicsDirectory
    let industryDirectory: DistrictIndustryDirectory
    let cityDirectory: DistrictCityDirectory
    let universityDirectory: DistrictUniversityDirectory

    private var population: Int? {
        populationDirectory.cachedPopulation(for: boundary)
    }

    private var demographics: DistrictDemographics? {
        demographicsDirectory.cachedDemographics(for: boundary)
    }

    private var topIndustries: [IndustryShare]? {
        industryDirectory.cachedTopIndustries(for: boundary)
    }

    private var topCities: [String]? {
        cityDirectory.cachedTopCities(for: boundary)
    }

    private var topUniversities: [String]? {
        universityDirectory.cachedTopUniversities(for: boundary)
    }

    /// Whether the Census Bureau has published figures for this district as
    /// drawn. A state that redrew since the newest edition would otherwise get
    /// the old district's numbers, which describe another area.
    private var hasCensusFigures: Bool {
        CongressionalDistrictMap.acsVintage(for: boundary) != nil
    }

    private static let populationFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    /// The outline's on-screen size: scaled to fill a 100pt box on its longer
    /// axis while keeping the district's true proportions, then trimmed to the
    /// outline's actual extent on the shorter axis. Sizing the frame to this (vs.
    /// a fixed 100×100) leaves no slack, so the outline sits flush in the corner
    /// and `FloatingCornerLayout`'s wrap zone matches its real height.
    private var outlineSize: CGSize {
        let maxDimension: CGFloat = 100
        let aspect = DistrictOutlineShape.aspectRatio(for: boundary.rings)
        guard aspect.isFinite, aspect > 0 else {
            return CGSize(width: maxDimension, height: maxDimension)
        }
        return aspect >= 1
            ? CGSize(width: maxDimension, height: maxDimension / aspect)
            : CGSize(width: maxDimension * aspect, height: maxDimension)
    }

    /// A labeled list of the district's headline Census demographics, with any
    /// figures the API couldn't compute omitted.
    @ViewBuilder
    private func demographicsSection(_ demographics: DistrictDemographics) -> some View {
        let rows: [(label: String, value: String)] = [
            demographics.medianHouseholdIncome.map {
                ("Median household income", $0.formatted(.currency(code: "USD").precision(.fractionLength(0))))
            },
            demographics.medianAge.map {
                ("Median age", "\($0.formatted(.number.precision(.fractionLength(1)))) years")
            },
            demographics.bachelorsOrHigherShare.map {
                ("Bachelor's degree or higher", $0.formatted(.percent.precision(.fractionLength(0))))
            },
            demographics.povertyShare.map {
                ("Poverty rate", $0.formatted(.percent.precision(.fractionLength(0))))
            },
            demographics.unemploymentShare.map {
                ("Unemployment rate", $0.formatted(.percent.precision(.fractionLength(0))))
            },
        ].compactMap { $0 }

        // Header and rows are wrapped in a tightly-spaced VStack so the section
        // reads as one group, with the surrounding stack providing the wider gap
        // that separates it from neighboring sections.
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Demographics")
                    .font(.subheadline.bold())
                    .accessibilityAddTraits(.isHeader)
                ForEach(rows, id: \.label) { row in
                    HStack {
                        Text(row.label)
                        Spacer()
                        Text(row.value)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @State private var titleIsMultiLine = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    FloatingCornerLayout(spacing: 16, floatSpacing: 16) {

                        DistrictOutlineShape(rings: boundary.rings) // First subview is the floater, pinned to the top-right corner
                            .fill(color.opacity(0.3))
                            .overlay(DistrictOutlineShape(rings: boundary.rings).stroke(color, lineWidth: 1.5))
                            .frame(width: outlineSize.width, height: outlineSize.height)
                            .accessibilityHidden(true)

                        Group {
                            if titleIsMultiLine {
                                Text(boundary.displayName)
                            } else {
                                Text(splitAfterFirstWord(boundary.displayName))
                            }
                        }
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .accessibilityAddTraits(.isHeader)
                        .background {
                            // Measurement logic moved to the background. Backgrounds don't participate in the layout sequence, completely nullifying the unwanted 16 spacing.
                            ViewThatFits(in: .horizontal) {
                                Text(boundary.displayName) // Option A: Fits completely on one line
                                    .font(.title2.bold())
                                    .lineLimit(1)
                                    .onAppear { titleIsMultiLine = false }

                                Color.clear // Option B: Text wraps, fallback triggered
                                    .onAppear { titleIsMultiLine = true }
                            }
                            .hidden() // Hides it visually, but still evaluates the sizing
                        }

                        Divider()

                        /*if let population {
                         Text("Population: \(Self.populationFormatter.string(from: NSNumber(value: population)) ?? "\(population)")")
                         .font(.subheadline)
                         .foregroundStyle(.secondary)
                         }*/

                        // Cities Section: nil while the fetch is in flight (show
                        // the spinner); non-nil but empty once loaded means the
                        // district has no data for this field (show nothing).
                        if let topCities {
                            if !topCities.isEmpty {
                                Text("Top Cities")
                                    .font(.subheadline.bold())
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(topCities, id: \.self) { city in
                                    spacedStatRow(city)
                                        .flowGap(4)
                                }
                            }
                        } else {
                            ProgressView("Loading cities...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 8)
                        }

                        // Demographics Section
                        if !hasCensusFigures {
                            Text("Census figures for these new district lines aren't out yet.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 8)
                        } else if let demographics {
                            demographicsSection(demographics)
                        } else if demographicsDirectory.isNotConfigured {
                            Text("Demographic data isn't available in this build.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 8)
                        } else {
                            ProgressView("Loading demographics...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 8)
                        }

                        // Industries Section, from the same Census figures as
                        // the demographics (and left out with them).
                        if hasCensusFigures {
                            if let topIndustries {
                                if !topIndustries.isEmpty {
                                    Text("Top Industries")
                                        .font(.subheadline.bold())
                                        .accessibilityAddTraits(.isHeader)
                                    ForEach(topIndustries, id: \.name) { industry in
                                        HStack {
                                            Text(industry.name)
                                            Spacer()
                                            Text(industry.share, format: .percent.precision(.fractionLength(0)))
                                        }
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .flowGap(4)
                                        .accessibilityElement(children: .combine)
                                    }
                                }
                            } else if industryDirectory.isNotConfigured {
                                Text("Industry data isn't available in this build.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.vertical, 8)
                            } else {
                                ProgressView("Loading industries...")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.vertical, 8)
                            }
                        }

                        // Universities Section
                        if let topUniversities {
                            if !topUniversities.isEmpty {
                                Text("Top Universities")
                                    .font(.subheadline.bold())
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(topUniversities, id: \.self) { university in
                                    spacedStatRow(university)
                                        .flowGap(4)
                                }
                            }
                        } else {
                            ProgressView("Loading universities...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.default, value: topCities)
                    .animation(.default, value: demographics)
                    .animation(.default, value: topIndustries)
                    .animation(.default, value: topUniversities)
                    .task {
                        await withTaskGroup(of: Void.self) { group in
                            group.addTask {
                                await populationDirectory.loadIfNeeded(for: boundary)
                            }

                            group.addTask {
                                await demographicsDirectory.loadIfNeeded(for: boundary)
                            }

                            group.addTask {
                                await industryDirectory.loadIfNeeded(for: boundary)
                            }

                            group.addTask {
                                await cityDirectory.loadIfNeeded(boundary: boundary)
                            }

                            group.addTask {
                                await universityDirectory.loadIfNeeded(boundary: boundary)
                            }
                        }
                    }

                    Divider()

                    if let representative {
                        NavigationLink(value: representative) {
                            RepresentativeRow(representative: representative)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("No representative currently on file for this district.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationDestination(for: Representative.self) { rep in
                RepresentativeDetailView(representative: rep)
            }
            // The profile's vote, alignment and bill rows push these.
            .navigationDestination(for: LegislationRef.self) { reference in
                MemberBillDetailView(reference: reference)
            }
            .navigationDestination(for: RepresentativeRef.self) { reference in
                MemberProfileDeepLinkView(bioguideID: reference.bioguideID)
            }
        }
    }

    func splitAfterFirstWord(_ text: String) -> String {
        // Find the first space in the string
        if let firstSpaceIndex = text.firstIndex(of: " ") {
            var modifiedText = text
            // Replace the space at that position with a newline character
            modifiedText.replaceSubrange(firstSpaceIndex...firstSpaceIndex, with: "\n")
            return modifiedText
        }
        // Return original text if it is only one word long
        return text
    }

}

/// The sheet shown when a state is tapped at state-level zoom: its name beside a
/// copy of its outline filled with its flag.
struct StateDetailSheet: View {
    let boundary: MapBoundary
    let senators: [Representative]
    let representatives: [Representative]
    let populationDirectory: StatePopulationDirectory
    let industryDirectory: StateIndustryDirectory
    let cityDirectory: StateCityDirectory
    let universityDirectory: StateUniversityDirectory

    private var governor: Governor? {
        GovernorDirectory.governor(forState: boundary.state)
    }

    private var population: Int? {
        populationDirectory.cachedPopulation(state: boundary.state)
    }

    private var topIndustries: [String]? {
        industryDirectory.cachedTopIndustries(state: boundary.state)
    }

    private var topCities: [String]? {
        cityDirectory.cachedTopCities(state: boundary.state)
    }

    private var topUniversities: [String]? {
        universityDirectory.cachedTopUniversities(state: boundary.state)
    }

    private static let populationFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(MapBoundary.stateName(for: boundary.state))
                                .font(.title2.bold())
                                .accessibilityAddTraits(.isHeader)
                            if let population {
                                Text("Population: \(Self.populationFormatter.string(from: NSNumber(value: population)) ?? "\(population)")")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            } else if populationDirectory.isNotConfigured {
                                Text("Population data isn't available in this build.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        StateFlagImage(state: boundary.state)
                            .frame(width: 90, height: 90)
                            .clipShape(DistrictOutlineShape(rings: boundary.rings))
                            .overlay(
                                DistrictOutlineShape(rings: boundary.rings)
                                    .stroke(.primary.opacity(0.85), lineWidth: 1.5)
                            )
                            .accessibilityHidden(true)
                    }
                    .task {
                        await populationDirectory.loadIfNeeded(state: boundary.state)
                        await industryDirectory.loadIfNeeded(state: boundary.state)
                        await cityDirectory.loadIfNeeded(state: boundary.state)
                        await universityDirectory.loadIfNeeded(state: boundary.state)
                    }

                    if let topIndustries, !topIndustries.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Top Industries")
                                .font(.subheadline.bold())
                                .accessibilityAddTraits(.isHeader)
                            ForEach(topIndustries, id: \.self) { industry in
                                Text(industry)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if industryDirectory.isNotConfigured {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Top Industries")
                                .font(.subheadline.bold())
                                .accessibilityAddTraits(.isHeader)
                            Text("Industry data isn't available in this build.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let topCities, !topCities.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Top Cities")
                                .font(.subheadline.bold())
                                .accessibilityAddTraits(.isHeader)
                            ForEach(topCities, id: \.self) { city in
                                spacedStatRow(city)
                            }
                        }
                    }

                    if let topUniversities, !topUniversities.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Top Universities")
                                .font(.subheadline.bold())
                                .accessibilityAddTraits(.isHeader)
                            ForEach(topUniversities, id: \.self) { university in
                                spacedStatRow(university)
                            }
                        }
                    }

                    if let governor {
                        Divider()

                        NavigationLink(value: governor) {
                            GovernorRow(governor: governor)
                        }
                        .buttonStyle(.plain)
                    }

                    if !senators.isEmpty {
                        Divider()

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(senators.indices, id: \.self) { index in
                                NavigationLink(value: senators[index]) {
                                    RepresentativeRow(representative: senators[index])
                                }
                                .buttonStyle(.plain)

                                if index < senators.count - 1 {
                                    Divider()
                                }
                            }
                        }
                    }

                    if !representatives.isEmpty {
                        Divider()

                        Text("House Delegation")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(representatives.indices, id: \.self) { index in
                                NavigationLink(value: representatives[index]) {
                                    RepresentativeRow(representative: representatives[index])
                                }
                                .buttonStyle(.plain)

                                if index < representatives.count - 1 {
                                    Divider()
                                }
                            }
                        }
                    }
                }
                .padding()
                .padding(.top, 16)
            }
            .navigationDestination(for: Governor.self) { governor in
                GovernorDetailView(governor: governor)
            }
            .navigationDestination(for: Representative.self) { rep in
                RepresentativeDetailView(representative: rep)
            }
            // The profile's vote, alignment and bill rows push these.
            .navigationDestination(for: LegislationRef.self) { reference in
                MemberBillDetailView(reference: reference)
            }
            .navigationDestination(for: RepresentativeRef.self) { reference in
                MemberProfileDeepLinkView(bioguideID: reference.bioguideID)
            }
        }
    }
}

/// Shown when tapping a country's outline on the world map: its flag, name,
/// curated leader (if any), and a political-process summary broken into the
/// same four topics for every country — government type, executive,
/// legislature, judiciary — so the sheet reads consistently no matter which
/// country was tapped. Falls back to a plain "no profile yet" message for
/// countries `CountryPoliticalProfileDirectory` hasn't been curated for.
struct CountryDetailSheet: View {
    let boundary: CountryBoundary
    let leader: CountryLeader?
    let profile: CountryPoliticalProfile?

    /// The earlier of the two curated directories' last-audited dates, so the
    /// footnote reflects whichever snapshot is staler.
    private var curatedSnapshotAsOf: Date {
        min(CountryLeaderDirectory.lastVerified, CountryPoliticalProfileDirectory.lastVerified)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(boundary.name)
                                .font(.title2.bold())
                                .accessibilityAddTraits(.isHeader)
                            if let leader {
                                Text(String(
                                    localized: "countryDetail.leaderSubheading",
                                    defaultValue: "\(leader.localizedTitle): \(leader.name)",
                                    comment: "Country detail sheet subheading: the leader's title followed by their name, e.g. “President: Jane Doe”."
                                ))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if let flagEmoji = CountryFlagDirectory.flagEmoji(forCountryID: boundary.id) {
                            Text(flagEmoji)
                                .font(.system(size: 56))
                                .accessibilityHidden(true)
                        }
                    }

                    if let profile {
                        profileSection(title: "Government Type", text: profile.governmentType)
                        profileSection(title: "Executive Branch", text: profile.executiveBranch)
                        profileSection(title: "Legislature", text: profile.legislativeBranch)
                        profileSection(title: "Judiciary", text: profile.judicialBranch)
                    } else {
                        Text("No political-process summary is on record for this country yet.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if leader != nil || profile != nil {
                        Text(String(
                            localized: "countryDetail.curatedSnapshotFootnote",
                            defaultValue: "Leadership and political-process details are a curated snapshot, current as of \(curatedSnapshotAsOf.formatted(.dateTime.month(.wide).year())).",
                            comment: "Country detail sheet footnote noting the leader and political-process data is a periodically hand-refreshed snapshot rather than a live feed, with the month and year it was last audited, e.g. “… current as of August 2026.”."
                        ))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    // The curated four-topic prose is English-only (full translation of
                    // ~670 paragraphs is a separate content decision); tell non-English
                    // locales so the untranslated block doesn't look like a bug.
                    if profile != nil, !Locale.currentLanguageIsEnglish {
                        Text(String(
                            localized: "countryDetail.englishOnlyProfileFootnote",
                            defaultValue: "Political-process summaries are available in English only.",
                            comment: "Country detail sheet footnote shown only in non-English app locales, noting the curated political-process prose is not translated."
                        ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
                .padding(.top, 16)
            }
        }
    }

    private func profileSection(title: LocalizedStringKey, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.bold())
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - World-zoom subdivision detail sheet

/// The per-country specifics the five world-zoom subdivision sheets differ by —
/// everything else (`NavigationStack` + `ScrollView` + header + member section +
/// load-state handling + accessibility traits) is shared by
/// `SubdivisionDetailSheet`.
struct SubdivisionDetailConfig<Boundary: SubdivisionBoundary, Member> {
    /// The sheet's bold title. Defaults to the boundary's `name`; Germany
    /// prefixes the Wahlkreis number.
    var title: (Boundary) -> Text = { Text($0.name) }
    /// The grey line under the title, e.g. "Westminster parliamentary constituency".
    var subtitle: LocalizedStringKey
    /// Bold header of the member section, e.g. "Member of Parliament".
    var memberRoleTitle: LocalizedStringKey
    /// VoiceOver label for the in-flight spinner.
    var loadingLabel: LocalizedStringKey
    /// Resolves the sitting member from the boundary's `name`.
    var lookup: @Sendable (String) async throws -> Member?
    /// The member's display name.
    var memberName: (Member) -> String
    /// The secondary grey line under the member's name (party / Fraktion).
    var memberDetail: (Member) -> String
    /// Shown when the lookup succeeds but no member is on record.
    var noMemberText: LocalizedStringKey
    /// Shown when the lookup throws.
    var loadFailedText: LocalizedStringKey
}

/// Shown when a Politica+ user taps an electoral subdivision on the world-zoom
/// map — a UK constituency, Canadian riding, Dáil constituency, Australian
/// electorate, German Wahlkreis, or French circonscription. Mirrors
/// `CountryDetailSheet`'s layout: a
/// title header plus one short section naming the sitting member, looked up live
/// from that country's roster. The per-country wording and lookup come from
/// `SubdivisionDetailConfig`.
struct SubdivisionDetailSheet<Boundary: SubdivisionBoundary, Member>: View {
    let boundary: Boundary
    let config: SubdivisionDetailConfig<Boundary, Member>

    private enum LoadState { case loading, loaded, failed }

    @State private var member: Member?
    @State private var loadState: LoadState = .loading

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        config.title(boundary)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(config.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)

                    memberSection
                }
                .padding()
                .padding(.top, 16)
            }
        }
        .task {
            loadState = .loading
            do {
                member = try await config.lookup(boundary.name)
                loadState = .loaded
            } catch {
                loadState = .failed
            }
        }
    }

    @ViewBuilder
    private var memberSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(config.memberRoleTitle)
                .font(.subheadline.bold())
                .accessibilityAddTraits(.isHeader)

            switch loadState {
            case .loading:
                ProgressView()
                    .accessibilityLabel(config.loadingLabel)
            case .loaded:
                if let member {
                    Text(config.memberName(member))
                        .font(.subheadline)
                    Text(config.memberDetail(member))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(config.noMemberText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            case .failed:
                Text(config.loadFailedText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Per-country configs

extension SubdivisionDetailConfig where Boundary == UKConstituencyBoundary, Member == UKMember {
    /// Westminster constituency → its sitting MP, from the members API.
    static var ukConstituency: Self {
        .init(
            subtitle: "Westminster parliamentary constituency",
            memberRoleTitle: "Member of Parliament",
            loadingLabel: "Loading member of Parliament",
            lookup: { try await UKParliamentService().member(forConstituency: $0) },
            memberName: \.name,
            memberDetail: \.party,
            noMemberText: "No sitting MP is on record for this constituency.",
            loadFailedText: "Couldn’t load this constituency’s MP."
        )
    }
}

extension SubdivisionDetailConfig where Boundary == CanadaRidingBoundary, Member == CanadaMember {
    /// Federal riding → its sitting MP, from the House of Commons roster.
    static var canadaRiding: Self {
        .init(
            subtitle: "Federal electoral district",
            memberRoleTitle: "Member of Parliament",
            loadingLabel: "Loading member of Parliament",
            lookup: { try await CanadaParliamentService().member(forRiding: $0) },
            memberName: \.name,
            memberDetail: \.party,
            noMemberText: "No sitting MP is on record for this riding.",
            loadFailedText: "Couldn’t load this riding’s MP."
        )
    }
}

extension SubdivisionDetailConfig where Boundary == IrelandConstituencyBoundary, Member == IrelandMember {
    /// Dáil constituency → one of its sitting TDs, from the Oireachtas roster.
    /// (A constituency returns three to five TDs; this surfaces the first match,
    /// enough to confirm the tap landed where the user expected.)
    static var irelandConstituency: Self {
        .init(
            subtitle: "Dáil Éireann constituency",
            memberRoleTitle: "Teachta Dála (TD)",
            loadingLabel: "Loading Teachta Dála",
            lookup: { try await OireachtasService().member(forConstituency: $0) },
            memberName: \.name,
            memberDetail: \.party,
            noMemberText: "No sitting TD is on record for this constituency.",
            loadFailedText: "Couldn’t load this constituency’s TD."
        )
    }
}

extension SubdivisionDetailConfig where Boundary == AustraliaElectorateBoundary, Member == AustraliaMember {
    /// Commonwealth electoral division → its sitting member of the House of
    /// Representatives, from the TheyVoteForYou roster.
    static var australiaElectorate: Self {
        .init(
            subtitle: "Commonwealth electoral division",
            memberRoleTitle: "Member of the House of Representatives",
            loadingLabel: "Loading member",
            lookup: { try await AustraliaParliamentService().member(forElectorate: $0) },
            memberName: \.name,
            memberDetail: \.party,
            noMemberText: "No sitting member is on record for this electorate.",
            loadFailedText: "Couldn’t load this electorate’s member."
        )
    }
}

extension SubdivisionDetailConfig where Boundary == GermanyWahlkreisBoundary, Member == GermanyMember {
    /// Bundestagswahlkreis → its sitting Mitglied des Bundestages, from the DIP
    /// roster. DIP populates each member's Wahlkreis name only sparsely (see
    /// `GermanyMember.wahlkreis`), so most constituencies fall through to the
    /// "no member on record" state until a richer source backs the lookup.
    static var germanyWahlkreis: Self {
        .init(
            title: { Text("Wahlkreis \($0.id) · \($0.name)") },
            subtitle: "Bundestagswahlkreis",
            memberRoleTitle: "Mitglied des Bundestages (MdB)",
            loadingLabel: "Loading member",
            lookup: { try await BundestagParliamentService().member(forWahlkreis: $0) },
            memberName: \.name,
            memberDetail: \.fraktion,
            noMemberText: "No sitting member is on record for this Wahlkreis.",
            loadFailedText: "Couldn’t load this Wahlkreis’s member."
        )
    }
}

extension SubdivisionDetailConfig where Boundary == FranceConstituencyBoundary, Member == FranceMember {
    /// Circonscription législative → its sitting député, from the
    /// `nosdeputes.fr` roster.
    static var franceConstituency: Self {
        .init(
            subtitle: "Assemblée nationale constituency",
            memberRoleTitle: "Député (Assemblée nationale)",
            loadingLabel: "Loading député",
            lookup: { try await AssembleeNationaleService().member(forConstituency: $0) },
            memberName: \.name,
            memberDetail: \.party,
            noMemberText: "No sitting député is on record for this constituency.",
            loadFailedText: "Couldn’t load this constituency’s député."
        )
    }
}

// MARK: - Brazil federal-unit detail sheet

/// Shown when a Politica+ user taps a Brazilian federal unit on the world-zoom
/// map. Brazil elects its 513 deputados by open-list proportional representation
/// *within each state*, so there is no single sitting member to name the way the
/// UK / Canada / Ireland / Australia / Germany subdivision sheets do — instead
/// this lists the unit's whole Câmara delegation, fetched live from
/// `BrazilCongressService.members(forUF:)`. Layout mirrors
/// `SubdivisionDetailSheet`: a title header plus one section, with loading /
/// empty / failed states.
struct BrazilStateDetailSheet: View {
    let boundary: BrazilStateBoundary

    private enum LoadState { case loading, loaded, failed }

    @State private var members: [BrazilMember] = []
    @State private var loadState: LoadState = .loading

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(boundary.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Brazilian federal unit")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)

                    delegationSection
                }
                .padding()
                .padding(.top, 16)
            }
        }
        .task {
            loadState = .loading
            do {
                members = try await BrazilCongressService().members(forUF: boundary.id)
                loadState = .loaded
            } catch {
                loadState = .failed
            }
        }
    }

    @ViewBuilder
    private var delegationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Câmara dos Deputados delegation")
                .font(.subheadline.bold())
                .accessibilityAddTraits(.isHeader)

            switch loadState {
            case .loading:
                ProgressView()
                    .accessibilityLabel("Loading delegation")
            case .loaded:
                if members.isEmpty {
                    Text("No deputados are on record for this federal unit.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(members) { member in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(member.name)
                                .font(.subheadline)
                            Text(member.party)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            case .failed:
                Text("Couldn’t load this federal unit’s delegation.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Netherlands province detail sheet

/// Shown when a Politica+ user taps a Dutch province on the world-zoom map.
/// Unlike the UK / Canada / Ireland / Australia / Germany subdivision sheets —
/// and even the Brazil federal-unit sheet, which still lists a statewide
/// delegation — there is nothing per-province to show here: all 150 Tweede
/// Kamer seats are elected in one nationwide constituency by open-list
/// proportional representation, so the province is drawn purely as a context
/// layer. The sheet just names the province and says so. Layout mirrors
/// `BrazilStateDetailSheet`'s title header plus one section.
struct NetherlandsProvinceDetailSheet: View {
    let boundary: NetherlandsProvinceBoundary

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(boundary.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Dutch province")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Representation")
                            .font(.subheadline.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("The Netherlands elects all 150 members of the Tweede Kamer in a single nationwide constituency by open-list proportional representation. Provinces have no seats of their own — this outline is shown for context only.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                .padding()
                .padding(.top, 16)
            }
        }
    }
}

/// Minimal sheet shown when a Politica+ user taps a Swedish county at world
/// zoom. Sweden fills the Riksdag's 349 seats by party-list PR across 29
/// multi-member constituencies grouped on the 21 counties (län), so — like
/// `NetherlandsProvinceDetailSheet` — the county outline is context only and
/// there is no single-member seat to resolve.
struct SwedenConstituencyDetailSheet: View {
    let boundary: SwedenConstituencyBoundary

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(boundary.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Swedish county")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Representation")
                            .font(.subheadline.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Sweden fills the Riksdag's 349 seats by party-list proportional representation across multi-member constituencies grouped on the counties. There is no single-member seat for a county — this outline is shown for context only.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                .padding()
                .padding(.top, 16)
            }
        }
    }
}

/// Minimal sheet shown when a Politica+ user taps a Norwegian electoral
/// district (valgdistrikt / pre-2020 fylke) at world zoom. Norway fills the
/// Storting's 169 seats by party-list PR across those 19 multi-member districts,
/// so — like `SwedenConstituencyDetailSheet` — the outline is context only and
/// there is no single-member seat to resolve.
struct NorwayCountyDetailSheet: View {
    let boundary: NorwayCountyBoundary

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(boundary.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Norwegian electoral district")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Representation")
                            .font(.subheadline.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Norway fills the Storting's 169 seats by party-list proportional representation across 19 multi-member electoral districts coinciding with the pre-2020 counties. There is no single-member seat for a district — this outline is shown for context only.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                .padding()
                .padding(.top, 16)
            }
        }
    }
}

/// A floating banner surfaced over the map when `ElectionDirectory` reports
/// an ongoing election, on Liquid Glass like the bar buttons above it.
/// Reveals the election's office/date only once Politica+ is unlocked — a
/// locked viewer sees a generic teaser instead, matching how `PoliticaPlusGate`
/// hides gated content elsewhere in the app.
struct ElectionBanner: View {
    let election: Election
    let isUnlocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isUnlocked ? "checkmark.seal.fill" : "lock.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    if isUnlocked {
                        Text(election.localizedOffice)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        Text(election.displayDate, style: .date)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("An Election Is Underway")
                            .font(.subheadline.bold())
                        Text("Unlock with Politica+")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .modifier(FloatingGlassCapsule())
        }
        .buttonStyle(.plain)
        // A Button already forms a single accessibility element and keeps its
        // button trait; an explicit label is all that's needed — `.accessibilityElement(children:)`
        // here would strip the trait so VoiceOver no longer announces it as
        // actionable.
        .accessibilityLabel(
            isUnlocked
                ? "\(election.localizedOffice), \(election.displayDate.formatted(date: .abbreviated, time: .omitted)). View election details."
                : "An election is underway. Unlock election details with Politica+."
        )
    }
}

/// Liquid Glass on iOS 26 and later; before that, the frosted capsule the
/// banner always had.
private struct FloatingGlassCapsule: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(.separator.opacity(0.4), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        }
    }
}

/// Sheet showing a curated election's full office/date/summary, presented
/// when a Politica+ user taps `ElectionBanner`.
struct ElectionDetailSheet: View {
    let election: Election

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(election.localizedOffice)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(election.displayDate, style: .date)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("What's on the Ballot")
                            .font(.subheadline.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(election.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)

                    // Curated election summaries are English-only; disclose that to
                    // non-English locales, mirroring the country sheet's footnote.
                    if !election.summary.isEmpty, !Locale.currentLanguageIsEnglish {
                        Text(String(
                            localized: "election.englishOnlySummaryFootnote",
                            defaultValue: "Election summaries are available in English only.",
                            comment: "Election detail sheet footnote shown only in non-English app locales, noting the curated election summary is not translated."
                        ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
                .padding(.top, 16)
            }
        }
    }
}

// MARK: - Locale helper

extension Locale {
    /// Whether the app is currently resolving strings in English. Used to gate
    /// "available in English only" footnotes on the curated-prose sheets above.
    static var currentLanguageIsEnglish: Bool {
        Locale.current.language.languageCode?.identifier == "en"
    }
}
