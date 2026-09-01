//
//  DistrictMapView.swift
//  EagleEye
//
//  The right "Map" tab: colored congressional-district outlines across the US,
//  fading to governor pins when zoomed out. State flags to be added in a future
//  update.
//

import SwiftUI
import MapKit
#if canImport(UIKit)
import UIKit
#endif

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
    private var nationalSenateDirectory: NationalSenateDirectory { mapData.nationalSenateDirectory }

    /// Whether the world country-outline overlay (and the wider camera range
    /// it needs to be visible) is available — gated behind Politica+.
    private var showWorldMap: Bool { politicaPlusStore.isUnlocked }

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

    /// Members to show as pins. Senators are excluded — they represent a whole
    /// state rather than a single district, so they have no "middle of the
    /// district" point to pin at.
    private var mappable: [Representative] {
        representatives.filter { $0.office == .representative }
    }

    private func rebuildPartyByDistrictCache() {
        partyByDistrictCache = Dictionary(
            nationalHouseDirectory.members.map { (Self.districtKey(state: $0.state, district: $0.district), $0.party) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// A lookup key combining state and district number; at-large districts use
    /// `0`, matching the bundled Census boundary data. Congress.gov gives a
    /// representative's state as a full name while the boundary data keys
    /// districts by postal code, so both sides are normalized to the postal code.
    static func districtKey(state: String, district: Int?) -> String {
        let code = SenateService.stateCode(for: state) ?? state
        return "\(code)-\(district ?? 0)"
    }

    var body: some View {
        NavigationStack {
            DistrictMapRepresentable(
                districtBoundaries: districtBoundaries,
                stateBoundaries: stateBoundaries,
                countryBoundaries: countryBoundaries,
                disputedBorders: disputedBorders,
                partyByDistrict: partyByDistrictCache,
                allRepresentatives: nationalHouseDirectory.members,
                colorSchemeIsDark: colorScheme == .dark,
                initialRegion: initialRegion,
                recenterRegion: recenterRegion,
                recenterTrigger: recenterTrigger,
                showIcons: showIcons,
                showWorldMap: showWorldMap,
                selectedDistrict: $selectedDistrict,
                selectedState: $selectedState,
                selectedCountry: $selectedCountry,
                isCentered: $isCenteredOnUserDistrict
            )
            .ignoresSafeArea()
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

    /// The boundary of the user's own district, i.e. their House member's
    /// district — `mappable` only ever contains the user's own delegation.
    private var userDistrictBoundary: MapBoundary? {
        mappable.first.flatMap(districtBoundary(for:))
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

    /// The House member who represents a given district, if any is on file.
    private func representative(for boundary: MapBoundary) -> Representative? {
        let key = Self.districtKey(state: boundary.state, district: boundary.district)
        return nationalHouseDirectory.members.first { Self.districtKey(state: $0.state, district: $0.district) == key }
    }

}

#if canImport(UIKit)

// MARK: - MKMapView bridge

/// Wraps an `MKMapView` and feeds it the district/state geometry as overlays.
/// The heavy lifting (culling, tiling, redraw) is MapKit's; this type only
/// rebuilds overlays when the underlying data actually changes and nudges the
/// crossfade + camera in `updateUIView`.
struct DistrictMapRepresentable: UIViewRepresentable {
    let districtBoundaries: [MapBoundary]
    let stateBoundaries: [MapBoundary]
    let countryBoundaries: [CountryBoundary]
    /// Disputed border lines, drawn dashed on top of `countryBoundaries` at
    /// the same zoom threshold — see `DisputedBorderLoader`.
    let disputedBorders: [DisputedBorder]
    let partyByDistrict: [String: Party]
    let allRepresentatives: [Representative]
    let colorSchemeIsDark: Bool
    let initialRegion: MKCoordinateRegion?
    let recenterRegion: MKCoordinateRegion?
    let recenterTrigger: Int
    let showIcons: Bool
    /// Whether the Politica+ world-outline overlay is unlocked. When false the
    /// camera stays bounded to the US as before and no country geometry is
    /// ever added to the map.
    let showWorldMap: Bool
    @Binding var selectedDistrict: MapBoundary?
    @Binding var selectedState: MapBoundary?
    @Binding var selectedCountry: CountryBoundary?
    @Binding var isCentered: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator

        let config = MKStandardMapConfiguration(emphasisStyle: .muted)
        config.pointOfInterestFilter = .excludingAll
        config.showsTraffic = false
        mapView.preferredConfiguration = config

        mapView.showsUserLocation = true
        mapView.showsCompass = true
        mapView.pointOfInterestFilter = .excludingAll
        mapView.setCameraBoundary(
            MKMapView.CameraBoundary(coordinateRegion: DistrictMapView.cameraBoundsRegion),
            animated: false
        )
        mapView.setCameraZoomRange(
            MKMapView.CameraZoomRange(maxCenterCoordinateDistance: DistrictMapView.maxCenterDistance),
            animated: false
        )

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        mapView.addGestureRecognizer(tap)

        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.hostMapView = mapView

        // Widen (or restore) the camera bounds when the Politica+ world map
        // unlocks or locks, so only an unlocked user can actually pan/zoom out
        // far enough to see other countries.
        if showWorldMap != coordinator.lastShowWorldMap {
            coordinator.lastShowWorldMap = showWorldMap
            let boundsRegion = showWorldMap ? DistrictMapView.worldCameraBoundsRegion : DistrictMapView.cameraBoundsRegion
            let maxDistance = showWorldMap ? DistrictMapView.worldMaxCenterDistance : DistrictMapView.maxCenterDistance
            mapView.setCameraBoundary(MKMapView.CameraBoundary(coordinateRegion: boundsRegion), animated: false)
            mapView.setCameraZoomRange(MKMapView.CameraZoomRange(maxCenterCoordinateDistance: maxDistance), animated: false)
        }

        // Rebuild the polygon overlays only when the geometry, party roster, or
        // color scheme changes — never on a camera move.
        let overlaySignature = "\(districtBoundaries.count)-\(stateBoundaries.count)-\(countryBoundaries.count)-\(disputedBorders.count)-\(partyByDistrict.count)-\(colorSchemeIsDark)-\(showWorldMap)"
        if overlaySignature != coordinator.overlaySignature {
            coordinator.overlaySignature = overlaySignature
            coordinator.rebuildOverlays(on: mapView)
        }
        coordinator.updateWorldOverlayVisibility(on: mapView)

        // Rebuild annotations only when the pinned members change (or the
        // world map's leader pins become available/unavailable).
        let annotationSignature = "\(allRepresentatives.count)-\(districtBoundaries.count)-\(stateBoundaries.count)-\(countryBoundaries.count)-\(showWorldMap)"
        if annotationSignature != coordinator.annotationSignature {
            coordinator.annotationSignature = annotationSignature
            coordinator.rebuildAnnotations(on: mapView)
        }

        if let initialRegion, !coordinator.didApplyInitialRegion {
            coordinator.didApplyInitialRegion = true
            mapView.setRegion(initialRegion, animated: false)
        }

        if recenterTrigger != coordinator.lastRecenterTrigger {
            coordinator.lastRecenterTrigger = recenterTrigger
            if let recenterRegion {
                mapView.setRegion(recenterRegion, animated: true)
            }
        }
        
        if showIcons != coordinator.lastShowIcons {
            coordinator.lastShowIcons = showIcons
            coordinator.updateAnnotationVisibility(on: mapView)
        }
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: DistrictMapRepresentable

        // Change-tracking so `updateUIView` only does real work when needed.
        var overlaySignature = ""
        var annotationSignature = ""
        var didApplyInitialRegion = false
        var lastRecenterTrigger = 0
        var lastShowIcons: Bool?
        var lastShowWorldMap: Bool?
        
        var arePinsVisible: Bool?

        /// Roles keyed by overlay identity, so `rendererFor` knows how to style
        /// each overlay MapKit asks it to draw.
        private enum Role {
            case fill(Party)
            case stateOutline
            case countryOutline(String)
            case disputedBorder
        }
        private var overlayRoles: [ObjectIdentifier: Role] = [:]
        private var renderers: [ObjectIdentifier: MKOverlayRenderer] = [:]

        /// The country-outline and disputed-border overlays built by the last
        /// `rebuildOverlays`, held here (rather than added to the map
        /// immediately) so they can be added/removed together as the camera
        /// crosses `worldOutlineZoomThreshold` without rebuilding the geometry
        /// each time. Disputed borders are added after country outlines so
        /// they draw on top of them.
        private var countryOverlayList: [MKMultiPolygon] = []
        private var disputedBorderOverlayList: [MKPolyline] = []
        private var worldOverlaysVisible = false

        /// One pin per country with a curated leader on record, built by the
        /// last `rebuildAnnotations` and held here (rather than added to the
        /// map immediately) so they can be added/removed together with the
        /// world outlines as the camera crosses `worldOutlineZoomThreshold`.
        private var leaderAnnotationList: [CountryLeaderAnnotation] = []
        
        /// Pre-clipped flag bitmaps keyed by state, kept so they survive an overlay
        /// rebuild (color-scheme change) without re-clipping.
        //private var clippedFlags: [String: ClippedFlag] = [:]
        /// Each state's flag as a live map overlay, so it's projected by MapKit
        /// exactly like the district and state-border polygons — glued to the map,
        /// no wobble. Kept keyed by state so a color-scheme rebuild can re-add them.
        //private var flagOverlays: [String: FlagOverlay] = [:]
        fileprivate weak var hostMapView: MKMapView?
        private var loadingFlagStates: Set<String> = []
        private var didPrefetchFlags = false

        init(_ parent: DistrictMapRepresentable) {
            self.parent = parent
        }

        // MARK: - Overlays

        func rebuildOverlays(on mapView: MKMapView) {
            mapView.removeOverlays(mapView.overlays)
            // Also drop any leader pins added by a prior `updateWorldOverlayVisibility`
            // pass — otherwise resetting `worldOverlaysVisible` below would let a
            // later visibility check re-add the same annotation instances on top
            // of themselves.
            mapView.removeAnnotations(leaderAnnotationList)
            overlayRoles.removeAll()
            renderers.removeAll()
            countryOverlayList.removeAll()
            disputedBorderOverlayList.removeAll()
            worldOverlaysVisible = false

            // The polygons themselves were already built off the main thread when
            // the boundaries loaded (see `MapBoundary.fillPolygons`). Here we only
            // wrap each boundary's polygons in an `MKMultiPolygon` and hand them to
            // MapKit — no vertex copying — then add them in one batch per level.

            // District fills, colored by party.
            var districtOverlays: [MKMultiPolygon] = []
            for boundary in parent.districtBoundaries {
                let key = DistrictMapView.districtKey(state: boundary.state, district: boundary.district)
                guard let party = parent.partyByDistrict[key],
                      !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .fill(party)
                districtOverlays.append(overlay)
            }
            mapView.addOverlays(districtOverlays, level: .aboveLabels)

            // State outlines, one overlay per state.
            var stateOverlays: [MKMultiPolygon] = []
            for boundary in parent.stateBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .stateOutline
                stateOverlays.append(overlay)
            }
            mapView.addOverlays(stateOverlays, level: .aboveLabels)

            // World country outlines + disputed border lines: built here but
            // not added to the map yet — `updateWorldOverlayVisibility` adds
            // them once the camera is zoomed out past
            // `worldOutlineZoomThreshold`, and only when the Politica+ world
            // map is unlocked.
            guard parent.showWorldMap else { return }
            for boundary in parent.countryBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .countryOutline(boundary.id)
                countryOverlayList.append(overlay)
            }
            for border in parent.disputedBorders {
                guard border.points.count > 1 else { continue }
                overlayRoles[ObjectIdentifier(border.polyline)] = .disputedBorder
                disputedBorderOverlayList.append(border.polyline)
            }
        }

        /// Adds or removes the country-outline overlays, disputed-border
        /// overlays, and leader pins together as the camera crosses
        /// `worldOutlineZoomThreshold`, so they only compete for attention
        /// once the user is zoomed out far enough to actually be looking at
        /// the rest of the world rather than a single US district or state.
        func updateWorldOverlayVisibility(on mapView: MKMapView) {
            guard parent.showWorldMap, !countryOverlayList.isEmpty else { return }
            let shouldShow = mapView.region.span.latitudeDelta > DistrictMapView.worldOutlineZoomThreshold
            guard shouldShow != worldOverlaysVisible else { return }
            worldOverlaysVisible = shouldShow
            if shouldShow {
                mapView.addOverlays(countryOverlayList, level: .aboveLabels)
                mapView.addOverlays(disputedBorderOverlayList, level: .aboveLabels)
                mapView.addAnnotations(leaderAnnotationList)
            } else {
                mapView.removeOverlays(countryOverlayList)
                mapView.removeOverlays(disputedBorderOverlayList)
                mapView.removeAnnotations(leaderAnnotationList)
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let oid = ObjectIdentifier(overlay)
            if let existing = renderers[oid] { return existing }

            /*if let flagOverlay = overlay as? FlagOverlay {
                let r = FlagOverlayRenderer(flagOverlay: flagOverlay)
                renderers[oid] = r
                return r
            }*/

            guard let role = overlayRoles[oid] else { return MKOverlayRenderer(overlay: overlay) }

            let renderer: MKOverlayRenderer
            switch role {
            case .fill(let party):
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = Self.partyUIColor(party, dark: parent.colorSchemeIsDark).withAlphaComponent(0.4)
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.5)
                r.lineWidth = 1
                r.alpha = 1.0 // Permanently fully opaque
                renderer = r
            case .stateOutline:
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = UIColor.label.withAlphaComponent(0.85)
                r.lineWidth = 2
                r.alpha = 1.0
                renderer = r
            case .countryOutline(let countryID):
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                // Tiles the country's flag emoji across its outline instead of a
                // flat fill. The pattern's phase isn't tied to map coordinates
                // (MapKit resets the drawing context per tile), so it can drift a
                // pixel or two between redraws — acceptable at the very-zoomed-out
                // level this overlay only shows at.
                if let flagImage = CountryFlagDirectory.flagImage(forCountryID: countryID) {
                    r.fillColor = UIColor(patternImage: flagImage)
                } else {
                    r.fillColor = nil
                }
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.6)
                r.lineWidth = 1
                r.alpha = 1.0
                renderer = r
            case .disputedBorder:
                // Dashed, mirroring how Google Maps distinguishes contested
                // borders from settled ones.
                let r = MKPolylineRenderer(polyline: overlay as! MKPolyline)
                r.strokeColor = UIColor.systemOrange.withAlphaComponent(0.85)
                r.lineWidth = 1.5
                r.lineDashPattern = [4, 3]
                r.alpha = 1.0
                renderer = r
            }
            renderers[oid] = renderer
            return renderer
        }

        private static func partyUIColor(_ party: Party, dark: Bool) -> UIColor {
            UIColor(DistrictMapPalette.color(for: party, dark: dark))
        }

        // MARK: - Flag loading
        // (Omitted unchanged flag clipping logic for brevity: loadFlagIfNeeded, clippedFlag, prefetchFlags, loadClippedFlag)

        private static let flagPixelsPerMapPoint: CGFloat = 1.0e-4
        private static let flagMaxPixelDimension: CGFloat = 768
        
        /*private func addFlagOverlay(_ flag: ClippedFlag, for state: String, on mapView: MKMapView) {
            if let existing = flagOverlays[state] {
                renderers.removeValue(forKey: ObjectIdentifier(existing))
                mapView.removeOverlay(existing)
            }
            let overlay = FlagOverlay(flag: flag, state: state)
            flagOverlays[state] = overlay
            mapView.addOverlay(overlay, level: .aboveRoads)
        }*/

        // MARK: - Annotations
        func updateAnnotationVisibility(on mapView: MKMapView) {
            let shouldShow = parent.showIcons //&& distance < 2_000_000

            // Only run the animation block if the visibility state actually needs to change
            guard shouldShow != arePinsVisible else { return }
            arePinsVisible = shouldShow

            UIView.animate(withDuration: 0.25) {
                for annotation in mapView.annotations {
                    if annotation is MKUserLocation { continue }
                    mapView.view(for: annotation)?.alpha = shouldShow ? 1.0 : 0.0
                }
            }

            // Now that the pins are visible, kick off the portrait fetches that
            // were deferred while zoomed out.
            if shouldShow {
                for annotation in mapView.annotations where !(annotation is MKUserLocation) {
                    (mapView.view(for: annotation) as? RepresentativePortraitAnnotationView)?.loadImageIfNeeded()
                }
            }
        }

        func rebuildAnnotations(on mapView: MKMapView) {
            let stale = mapView.annotations.filter { !($0 is MKUserLocation) }
            mapView.removeAnnotations(stale)
            leaderAnnotationList.removeAll()

            // The user's own House delegation, pinned at the district's middle.
            for rep in parent.allRepresentatives {
                guard let boundary = parent.districtBoundaries.first(where: {
                    DistrictMapView.districtKey(state: $0.state, district: $0.district)
                        == DistrictMapView.districtKey(state: rep.state, district: rep.district)
                }) else { continue }
                mapView.addAnnotation(RepresentativeAnnotation(representative: rep, coordinate: boundary.centroid))
            }
            // Note: Governors loop removed.

            // Country-leader pins: built here but not added to the map unless
            // the world outlines are already showing — mirrors
            // `rebuildOverlays`/`updateWorldOverlayVisibility`'s held-list
            // pattern so they toggle with the outlines as the camera crosses
            // `worldOutlineZoomThreshold`.
            guard parent.showWorldMap else { return }
            for boundary in parent.countryBoundaries {
                guard let leader = CountryLeaderDirectory.leader(forCountryID: boundary.id) else { continue }
                leaderAnnotationList.append(CountryLeaderAnnotation(leader: leader, coordinate: boundary.centroid))
            }
            if worldOverlaysVisible {
                mapView.addAnnotations(leaderAnnotationList)
            }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }

            if let leaderAnnotation = annotation as? CountryLeaderAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: LeaderAnnotationView.reuseIdentifier)
                    as? LeaderAnnotationView
                    ?? LeaderAnnotationView(annotation: annotation, reuseIdentifier: LeaderAnnotationView.reuseIdentifier)
                view.annotation = annotation
                view.configure(with: leaderAnnotation.leader)
                view.alpha = parent.showIcons ? 1.0 : 0.0
                return view
            }

            guard let rep = annotation as? RepresentativeAnnotation else { return nil }

            let view = mapView.dequeueReusableAnnotationView(withIdentifier: RepresentativePortraitAnnotationView.reuseIdentifier)
                as? RepresentativePortraitAnnotationView
                ?? RepresentativePortraitAnnotationView(annotation: annotation, reuseIdentifier: RepresentativePortraitAnnotationView.reuseIdentifier)
            view.annotation = annotation
            view.configure(with: rep.representative)
            
            let shouldShow = parent.showIcons
            view.alpha = shouldShow ? 1.0 : 0.0
            if shouldShow { view.loadImageIfNeeded() }
            
            return view
            
            /*
            // Only fetch the portrait when the pin is actually visible. When
            // zoomed out the pins are hidden, so loading them just floods the
            // shared URL session with hundreds of requests for photos no one
            // can see — which is what starved every other image load.
            let isZoomedIn = mapView.camera.centerCoordinateDistance < 2_000_000
            view.alpha = isZoomedIn ? 1.0 : 0.0
            if isZoomedIn { view.loadImageIfNeeded() }
            return view*/
        }

        // MARK: - Camera

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            updateCenteredState(for: mapView.region)
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            updateAnnotationVisibility(on: mapView)
            updateWorldOverlayVisibility(on: mapView)
        }

        private func updateCenteredState(for region: MKCoordinateRegion) {
            guard let target = parent.recenterRegion else { return }
            let latTolerance = target.span.latitudeDelta * 0.25
            let lonTolerance = target.span.longitudeDelta * 0.25
            let centered = abs(region.center.latitude - target.center.latitude) < latTolerance
                && abs(region.center.longitude - target.center.longitude) < lonTolerance
            if centered != parent.isCentered {
                parent.isCentered = centered
            }
        }

        // MARK: - Tap handling

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let mapView = gesture.view as? MKMapView else { return }
            let point = gesture.location(in: mapView)
            let coordinate = mapView.convert(point, toCoordinateFrom: mapView)

            // Convert the GPS coordinate into a 2D map point for the MKMapRect check
            let tapMapPoint = MKMapPoint(coordinate)

            // Once zoomed out past the world-outline threshold, districts are
            // no longer on screen — a tap there selects a country instead,
            // mirroring the same bounding-box-then-raycast fast path.
            if parent.showWorldMap, mapView.region.span.latitudeDelta > DistrictMapView.worldOutlineZoomThreshold {
                parent.selectedCountry = parent.countryBoundaries.first { boundary in
                    guard boundary.boundingBox.contains(tapMapPoint) else { return false }
                    return boundary.contains(coordinate)
                }
                return
            }

            parent.selectedDistrict = parent.districtBoundaries.first { boundary in
                // FAST PATH: Does the tap fall inside the district's rough bounding box?
                // This takes nanoseconds and eliminates ~433 districts immediately.
                guard boundary.boundingBox.contains(tapMapPoint) else {
                    return false
                }

                // SLOW PATH: Run the heavy raycasting math only on the 1 or 2
                // districts whose bounding boxes actually encompass the tap.
                return boundary.contains(coordinate)
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

/*
/// One state's flag, pre-clipped to its outline (see `Coordinator.clippedFlag`),
/// positioned by its bounding rect in map space. Drawn on the map by a
/// `FlagOverlayRenderer`.
struct ClippedFlag {
    let mapRect: MKMapRect
    let image: CGImage
}

/// A state's pre-clipped flag as a map overlay, so MapKit projects it exactly
/// like the district and border polygons — glued to the map with no wobble.
final class FlagOverlay: NSObject, MKOverlay {
    let state: String
    let image: CGImage
    let boundingMapRect: MKMapRect
    let coordinate: CLLocationCoordinate2D

    init(flag: ClippedFlag, state: String) {
        self.state = state
        self.image = flag.image
        self.boundingMapRect = flag.mapRect
        self.coordinate = MKMapPoint(x: flag.mapRect.midX, y: flag.mapRect.midY).coordinate
    }
}

/// Draws a `FlagOverlay`'s bitmap across its bounding rect. The bitmap is already
/// clipped to the state's outline and oriented in map space (y grows south), so
/// we only flip for Core Graphics' bottom-up context. Drawing the whole image at
/// its full rect in every tile keeps edges pixel-aligned, so there are no seams.
final class FlagOverlayRenderer: MKOverlayRenderer {
    private let image: CGImage

    init(flagOverlay: FlagOverlay) {
        self.image = flagOverlay.image
        super.init(overlay: flagOverlay)
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let rect = self.rect(for: overlay.boundingMapRect)
        context.saveGState()
        // Default (not .high) interpolation: it's markedly cheaper per tile, so
        // flags render fast enough to keep up with quick panning. Drawing the whole
        // image at its full rect in every tile keeps edges pixel-identical across
        // tiles.
        context.interpolationQuality = .default
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        context.restoreGState()
    }
}*/

#endif

#if DEBUG
#Preview {
    DistrictMapView(representatives: SampleData.representatives, userCoordinate: nil, mapData: MapDataStore(), politicaPlusStore: PoliticaPlusStore())
}
#endif
