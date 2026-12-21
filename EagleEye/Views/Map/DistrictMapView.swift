//
//  DistrictMapView.swift
//  EagleEye
//
//  The right "Map" tab: party-colored congressional districts with their
//  representatives' pins (and, during an election, dots for early-voting
//  sites) when zoomed in; governor-tinted states with their governors' pins
//  once zoomed out to the state map. One tier is drawn at a time — see
//  `DistrictMapRepresentable` and `MapTierPolicy`. State flags to be added in
//  a future update.
//

import SwiftUI
import MapKit

struct DistrictMapView: View {
    let representatives: [Representative]
    /// The user's last resolved coordinate, if any — lets the map center on
    /// roughly the right place immediately, before the (much slower) district
    /// boundary parsing and lookup finish.
    let userCoordinate: CLLocationCoordinate2D?

    /// Shared, prefetched map data (boundaries + national rosters), warmed by
    /// `ContentView` in the background so this tab opens instantly. The rest of
    /// the view reads it through the accessors below and is otherwise unchanged.
    let mapData: MapDataStore
    /// Gates the "other countries" world outline overlay — see
    /// `showWorldMap` below.
    let politicaPlusStore: PoliticaPlusStore

    private var stateBoundaries: [MapBoundary] { mapData.stateBoundaries }
    private var districtBoundaries: [MapBoundary] { mapData.districtBoundaries }
    private var countryBoundaries: [CountryBoundary] { mapData.countryBoundaries }
    private var disputedBorders: [DisputedBorder] { mapData.disputedBorders }
    private var nationalHouseDirectory: NationalHouseDirectory { mapData.nationalHouseDirectory }
    /// The House members drawn on the districts: the roster whose Congress's
    /// map `districtBoundaries` is (see `MapDataStore.houseMembersOnDistrictMap`).
    private var houseMembersOnMap: [Representative] { mapData.houseMembersOnDistrictMap }
    private var nationalSenateDirectory: NationalSenateDirectory { mapData.nationalSenateDirectory }

    /// Early-voting sites and ballot drop boxes to dot the district tier
    /// with while an election is running. Empty otherwise.
    var votingLocations: [VotingLocation] = []

    /// Whether the world country-outline overlay (and the wider camera range
    /// it needs to be visible) is available — gated behind Politica+.
    ///
    /// Parked for this release (owner, 2026-10-20): the map is U.S.-only for
    /// now — districts, states and governors — while the other-countries
    /// layer and its leader pins wait for their own pass. Restore the
    /// commented line to bring the world map back.
    // private var showWorldMap: Bool { politicaPlusStore.isUnlocked }
    private var showWorldMap: Bool { false }

    /// The election counted as ongoing right now, if any, surfaced as a
    /// banner over the map (see `electionBanner`). The app only has
    /// delegation data for U.S. users, so "the user's country" is always
    /// "USA" here, matching `ContentView`'s same hardcoding.
    private var ongoingElection: Election? {
        ElectionDirectory.ongoingElection(forCountryID: "USA")
    }

    @State private var selectedDistrict: MapBoundary?
    @State private var selectedState: MapBoundary?
    @State private var selectedCountry: CountryBoundary?
    /// The tapped world-zoom electoral subdivision, if any. All five per-country
    /// layers share this one selection + one `.sheet(item:)` (see
    /// `subdivisionLayers`) instead of a `@State` and a modifier each.
    @State private var selectedSubdivision: SubdivisionSelection?
    /// The early-voting site whose dot was tapped.
    @State private var selectedVotingLocation: VotingLocation?
    @State private var selectedElection: Election?
    @State private var isPresentingElectionPaywall = false
    @State private var hasSetInitialRegion = false
    @State private var hasCenteredOnUserDistrict = false
    @State private var isCenteredOnUserDistrict = false
    @State private var showIcons = true
    /// The region the map opens on: a rough metro-wide box around the user's
    /// coordinate, applied once so the map isn't pointed at MapKit's generic
    /// default view while boundaries load.
    @State private var initialRegion: MKCoordinateRegion?
    /// Bumped to ask the map to animate back to the user's district. Every
    /// increment is one recenter request the representable applies.
    @State private var recenterTrigger = 0

    /// `partyByDistrict`, rebuilt only when the underlying roster actually
    /// changes rather than on every access.
    @State private var partyByDistrictCache: [String: Party] = [:]
    /// Changes whenever the drawn map or the members on it do, even when the
    /// counts don't (the January switch to a new Congress keeps 437 districts),
    /// so the representable knows to redraw the fills and pins.
    @State private var districtDataVersion = 0
    @State private var populationDirectory = DistrictPopulationDirectory()
    @State private var demographicsDirectory = DistrictDemographicsDirectory()
    @State private var industryDirectory = DistrictIndustryDirectory()
    @State private var cityDirectory = DistrictCityDirectory()
    @State private var universityDirectory = DistrictUniversityDirectory()
    @State private var statePopulationDirectory = StatePopulationDirectory()
    @State private var stateIndustryDirectory = StateIndustryDirectory()
    @State private var stateCityDirectory = StateCityDirectory()
    @State private var stateUniversityDirectory = StateUniversityDirectory()

    @Environment(\.colorScheme) private var colorScheme

    /// Keeps the camera from panning/zooming out to the rest of the globe —
    /// every district, state, and territory this app tracks (CONUS, Alaska,
    /// Hawaii, Puerto Rico, DC) sits within this box.
    static let cameraBoundsRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 45, longitude: -122),
        span: MKCoordinateSpan(latitudeDelta: 40, longitudeDelta: 105)
    )
    static let maxCenterDistance: CLLocationDistance = 12_000_000

    /// The wider camera bounds used once the Politica+ world outline overlay
    /// is showing, so the user can actually pan/zoom out far enough to see
    /// other countries instead of staying locked to the US bounding box.
    static let worldCameraBoundsRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 15, longitude: 10),
        span: MKCoordinateSpan(latitudeDelta: 170, longitudeDelta: 340)
    )
    static let worldMaxCenterDistance: CLLocationDistance = 20_000_000

    /// The camera's latitude span, past which the country-outline overlay
    /// switches on — zoomed in past this the map shows US districts/states
    /// as usual, with no world outlines competing for attention.
    static let worldOutlineZoomThreshold: CLLocationDegrees = 20

    // The district ↔ state tier switch (where districts give way to the
    // governor-tinted state map, taps select a state, and the governor pins
    // appear) is decided by `MapTierPolicy`: a latitude span that is never
    // below `MapTierPolicy.baselineStateTierSpan` and never inside the user's
    // own district framing, with hysteresis so it can't flap mid-pinch.

    /// Members to show as pins. Senators are excluded — they represent a whole
    /// state rather than a single district, so they have no "middle of the
    /// district" point to pin at.
    private var mappable: [Representative] {
        representatives.filter { $0.office == .representative }
    }

    /// The district key of the user's own district on the drawn map, so its
    /// pin is never the one MapKit hides when neighbouring pins overlap.
    private var userDistrictKeys: Set<String> {
        userDistrictBoundary.map { [Self.districtKey(state: $0.state, district: $0.district)] } ?? []
    }

    private func rebuildPartyByDistrictCache() {
        let members = houseMembersOnMap
        partyByDistrictCache = Dictionary(
            members.map { (Self.districtKey(state: $0.state, district: $0.district), $0.party) },
            uniquingKeysWith: { first, _ in first }
        )
        var hasher = Hasher()
        hasher.combine(mapData.districtMapCongress)
        for member in members {
            hasher.combine(member.bioguideID)
            hasher.combine(member.state)
            hasher.combine(member.district)
            hasher.combine(member.party)
        }
        districtDataVersion = hasher.finalize()
    }

    /// A lookup key combining state and district number; at-large districts use
    /// `0`, matching the bundled Census boundary data. Congress.gov gives a
    /// representative's state as a full name while the boundary data keys
    /// districts by postal code, so both sides are normalized to the postal code.
    static func districtKey(state: String, district: Int?) -> String {
        let code = SenateService.stateCode(for: state) ?? state
        return "\(code)-\(district ?? 0)"
    }

    /// A tapped world-zoom subdivision, boxed as its own identifiable value so
    /// the five per-country layers share one `.sheet(item:)` rather than a
    /// binding and a modifier each. `id` is prefixed with the layer kind since
    /// two countries' national boundary datasets can reuse the same code.
    private struct SubdivisionSelection: Identifiable {
        let id: String
        let makeSheet: () -> AnyView
    }

    /// Every world-zoom electoral-subdivision layer, one entry per country: the
    /// bundled `SubdivisionBoundary` geometry from `MapDataStore` paired with a
    /// tap callback that records the hit — and how to build its detail sheet —
    /// into `selectedSubdivision`. Adding a country is one entry here; the
    /// overlay build, renderer, hit-test, and sheet plumbing all drive off it.
    private var subdivisionLayers: [DistrictMapRepresentable.SubdivisionLayer] {
        func layer<Boundary: SubdivisionBoundary>(
            _ kind: SubdivisionLayerKind,
            as _: Boundary.Type,
            sheet: @escaping (Boundary) -> AnyView
        ) -> DistrictMapRepresentable.SubdivisionLayer {
            DistrictMapRepresentable.SubdivisionLayer(
                boundaries: mapData.subdivisionBoundaries[kind] ?? []
            ) { hit in
                guard let typed = hit as? Boundary else { return }
                selectedSubdivision = SubdivisionSelection(id: "\(kind)-\(typed.id)") {
                    sheet(typed)
                }
            }
        }

        return [
            layer(.ukConstituency, as: UKConstituencyBoundary.self) {
                AnyView(SubdivisionDetailSheet(boundary: $0, config: .ukConstituency))
            },
            layer(.canadaRiding, as: CanadaRidingBoundary.self) {
                AnyView(SubdivisionDetailSheet(boundary: $0, config: .canadaRiding))
            },
            layer(.irelandConstituency, as: IrelandConstituencyBoundary.self) {
                AnyView(SubdivisionDetailSheet(boundary: $0, config: .irelandConstituency))
            },
            layer(.australiaElectorate, as: AustraliaElectorateBoundary.self) {
                AnyView(SubdivisionDetailSheet(boundary: $0, config: .australiaElectorate))
            },
            layer(.germanyWahlkreis, as: GermanyWahlkreisBoundary.self) {
                AnyView(SubdivisionDetailSheet(boundary: $0, config: .germanyWahlkreis))
            },
            // Brazil elects deputados statewide, not by district, so a tapped
            // federal unit surfaces its whole delegation — its own sheet rather
            // than the single-member `SubdivisionDetailSheet`.
            layer(.brazilState, as: BrazilStateBoundary.self) {
                AnyView(BrazilStateDetailSheet(boundary: $0))
            },
            // The Netherlands elects all 150 Tweede Kamer seats nationwide, so
            // a tapped provincie is context only — its sheet just names the
            // province and notes there is no per-province representation.
            layer(.netherlandsProvince, as: NetherlandsProvinceBoundary.self) {
                AnyView(NetherlandsProvinceDetailSheet(boundary: $0))
            },
            // Sweden fills the Riksdag's 349 seats by multi-member PR across
            // constituencies grouped on the counties, so a tapped county is
            // context only — its sheet names the county and notes there is no
            // single-member seat.
            layer(.swedenConstituency, as: SwedenConstituencyBoundary.self) {
                AnyView(SwedenConstituencyDetailSheet(boundary: $0))
            },
            // Norway fills the Storting's 169 seats by multi-member PR across
            // the 19 valgdistrikter coinciding with the pre-2020 counties, so a
            // tapped district is context only — its sheet names the district and
            // notes there is no single-member seat.
            layer(.norwayCounty, as: NorwayCountyBoundary.self) {
                AnyView(NorwayCountyDetailSheet(boundary: $0))
            },
            layer(.franceConstituency, as: FranceConstituencyBoundary.self) {
                AnyView(SubdivisionDetailSheet(boundary: $0, config: .franceConstituency))
            },
        ]
    }

    var body: some View {
        NavigationStack {
            DistrictMapRepresentable(
                districtBoundaries: districtBoundaries,
                stateBoundaries: stateBoundaries,
                countryBoundaries: countryBoundaries,
                disputedBorders: disputedBorders,
                subdivisionLayers: subdivisionLayers,
                partyByDistrict: partyByDistrictCache,
                allRepresentatives: houseMembersOnMap,
                districtDataVersion: districtDataVersion,
                userDistrictKeys: userDistrictKeys,
                votingLocations: votingLocations,
                colorSchemeIsDark: colorScheme == .dark,
                initialRegion: initialRegion,
                recenterRegion: recenterRegion,
                recenterTrigger: recenterTrigger,
                showIcons: showIcons,
                showWorldMap: showWorldMap,
                selectedDistrict: $selectedDistrict,
                selectedState: $selectedState,
                selectedCountry: $selectedCountry,
                selectedVotingLocation: $selectedVotingLocation,
                isCentered: $isCenteredOnUserDistrict
            )
            .ignoresSafeArea()
            // Replaces the default opaque nav-bar background (hidden below) with
            // a glass scrim that is full material at the very top and fades to
            // fully transparent lower down, so the map shows through underneath
            // while the "District Map" title stays legible.
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.5),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 96)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
            // The recenter control lives outside the ignored safe area so it
            // stays clear of the home indicator and nav bar.
            .overlay(alignment: .topTrailing) {
                glassToolbar
                    .padding()
            }
            .overlay(alignment: .top) {
                if let ongoingElection {
                    ElectionBanner(election: ongoingElection, isUnlocked: politicaPlusStore.isUnlocked) {
                        if politicaPlusStore.isUnlocked {
                            selectedElection = ongoingElection
                        } else {
                            isPresentingElectionPaywall = true
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("District Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .task {
                if !hasSetInitialRegion, let userCoordinate {
                    hasSetInitialRegion = true
                    initialRegion = wideRegion(centeredOn: userCoordinate)
                }
                // Boundaries and rosters are normally already warm from the
                // launch prefetch; this awaits that work (or runs it now if the
                // user reached the map before it finished). `prefetch()` is
                // idempotent, so a completed prefetch returns immediately.
                await mapData.prefetch()
                centerOnUserDistrictIfNeeded()
                rebuildPartyByDistrictCache()
                // Portraits load on demand: MapKit builds a pin's view only when
                // it scrolls on screen, and CachedAsyncImage fetches then. No bulk
                // prefetch — it just monopolized the shared URLSession's per-host
                // connections and starved the photo the user actually tapped.
            }
            .onChange(of: representatives) { centerOnUserDistrictIfNeeded() }
            .onChange(of: nationalHouseDirectory.members) { _, _ in
                rebuildPartyByDistrictCache()
                // The user's district is found through this roster, which on a
                // first launch can arrive after both their reps and the lines.
                centerOnUserDistrictIfNeeded()
            }
            // A roster from another Congress needs that Congress's lines; until
            // they load, `houseMembersOnMap` is empty rather than mismatched.
            .onChange(of: nationalHouseDirectory.congress) { _, _ in
                Task { await mapData.matchDistrictMapToHouseRoster() }
            }
            .onChange(of: mapData.districtMapCongress) { _, _ in
                rebuildPartyByDistrictCache()
                centerOnUserDistrictIfNeeded()
            }
            .sheet(item: $selectedDistrict) { boundary in
                DistrictDetailSheet(
                    boundary: boundary,
                    color: fillColor(for: boundary),
                    representative: representative(for: boundary),
                    populationDirectory: populationDirectory,
                    demographicsDirectory: demographicsDirectory,
                    industryDirectory: industryDirectory,
                    cityDirectory: cityDirectory,
                    universityDirectory: universityDirectory
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color(.systemBackground))
            }
            .sheet(item: $selectedState) { boundary in
                StateDetailSheet(
                    boundary: boundary,
                    senators: nationalSenateDirectory.senators(forState: boundary.state),
                    representatives: nationalHouseDirectory.representatives(forState: boundary.state),
                    populationDirectory: statePopulationDirectory,
                    industryDirectory: stateIndustryDirectory,
                    cityDirectory: stateCityDirectory,
                    universityDirectory: stateUniversityDirectory
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedCountry) { boundary in
                CountryDetailSheet(
                    boundary: boundary,
                    leader: CountryLeaderDirectory.leader(forCountryID: boundary.id),
                    profile: CountryPoliticalProfileDirectory.profile(forCountryID: boundary.id)
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedSubdivision) { selection in
                selection.makeSheet()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedVotingLocation) { location in
                VotingSiteDetailSheet(location: location, origin: userCoordinate)
                    .presentationDetents([.fraction(0.4), .medium])
                    .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedElection) { election in
                ElectionDetailSheet(election: election)
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $isPresentingElectionPaywall) {
                PoliticaPlusPaywallView(store: politicaPlusStore)
            }
        }
    }

    /// The fill color for a district's sheet swatch: its representative's party
    /// color, or clear if no member matches it. Blue and red run slightly
    /// brighter in dark mode, where the stock system colors read too dark.
    private func fillColor(for boundary: MapBoundary) -> Color {
        guard let party = partyByDistrictCache[Self.districtKey(state: boundary.state, district: boundary.district)] else {
            return .clear
        }
        return DistrictMapPalette.color(for: party, dark: colorScheme == .dark)
    }

    /// The boundary matching a representative's state and district, if loaded.
    private func districtBoundary(for rep: Representative) -> MapBoundary? {
        let key = Self.districtKey(state: rep.state, district: rep.district)
        return districtBoundaries.first { Self.districtKey(state: $0.state, district: $0.district) == key }
    }

    /// The user's own district on the drawn map: their House member's, found
    /// by Bioguide ID in the map's roster rather than by district number, which
    /// in a new Congress's first days may be from another Congress's map than
    /// the one drawn. Failing that, the district their location falls in.
    private var userDistrictBoundary: MapBoundary? {
        let ids = Set(mappable.compactMap(\.bioguideID))
        if !ids.isEmpty,
           let member = houseMembersOnMap.first(where: { $0.bioguideID.map(ids.contains) ?? false }),
           let boundary = districtBoundary(for: member) {
            return boundary
        }
        return userCoordinate.flatMap(mapData.district(at:))
    }

    /// The region the recenter button (and initial auto-center) targets:
    /// framing the user's whole district, falling back to a metro-wide box.
    private var recenterRegion: MKCoordinateRegion? {
        if let boundary = userDistrictBoundary {
            return region(for: boundary)
        }
        if let userCoordinate {
            return wideRegion(centeredOn: userCoordinate)
        }
        return nil
    }

    /// A region tightly framing a district's full extent, with a little padding.
    private func region(for boundary: MapBoundary) -> MKCoordinateRegion {
        let points = boundary.rings.flatMap { $0 }
        guard let minLat = points.map(\.latitude).min(),
              let maxLat = points.map(\.latitude).max(),
              let minLon = points.map(\.longitude).min(),
              let maxLon = points.map(\.longitude).max()
        else {
            return MKCoordinateRegion(
                center: boundary.centroid,
                span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)
            )
        }
        let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2)
        let span = MKCoordinateSpan(
            latitudeDelta: max((maxLat - minLat) * 1.3, 0.3),
            longitudeDelta: max((maxLon - minLon) * 1.3, 0.3)
        )
        return MKCoordinateRegion(center: center, span: span)
    }

    /// A coarse, roughly metro-area-wide region around a coordinate.
    private func wideRegion(centeredOn coordinate: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 2, longitudeDelta: 2)
        )
    }

    /// Frames the user's district the first time both their representative and
    /// the district geometry are available, so the map settles on home. Only
    /// fires once — after that, the user's own panning takes over.
    private func centerOnUserDistrictIfNeeded() {
        guard !hasCenteredOnUserDistrict, userDistrictBoundary != nil else { return }
        hasCenteredOnUserDistrict = true
        isCenteredOnUserDistrict = true
        recenterTrigger += 1
    }

    /// A floating "liquid glass" toolbar for map controls.
    private var glassToolbar: some View {
        HStack(spacing: 20) {
            Button {
                withAnimation { showIcons.toggle() }
            } label: {
                Image(systemName: showIcons ? "person" : "person.slash")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 24, height: 24)
            }
            .foregroundStyle(showIcons ? Color.primary : Color.secondary)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityLabel(showIcons ? "Hide representative pins" : "Show representative pins")

            Divider()
                .frame(height: 16)
                .accessibilityHidden(true)

            Button {
                isCenteredOnUserDistrict = true
                recenterTrigger += 1
            } label: {
                Image(systemName: isCenteredOnUserDistrict ? "location.fill" : "location")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 24, height: 24)
            }
            .foregroundStyle(Color.primary) //isCenteredOnUserDistrict ? Color.blue : Color.primary)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityLabel("Center on my district")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial) // Liquid Glass effect
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.separator.opacity(0.4), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
    }

    /// The House member who represents a given district, if any is on file
    /// for the Congress whose map it's from.
    private func representative(for boundary: MapBoundary) -> Representative? {
        mapData.houseMember(for: boundary)
    }

}

#if DEBUG
#Preview {
    DistrictMapView(representatives: SampleData.representatives, userCoordinate: nil, mapData: MapDataStore(), politicaPlusStore: PoliticaPlusStore())
}
#endif
