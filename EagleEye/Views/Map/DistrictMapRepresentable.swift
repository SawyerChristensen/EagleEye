//
//  DistrictMapRepresentable.swift
//  EagleEye
//
//  The `UIViewRepresentable` that bridges an `MKMapView` into the "Map" tab,
//  plus its `Coordinator` (overlay/annotation rebuilds, tier switching, camera
//  bounds, tap hit-testing). The `DistrictMapView` SwiftUI screen that drives
//  it lives in `DistrictMapView.swift`.
//
//  The map has two tiers, and only one is ever drawn at a time (see
//  `MapTierPolicy` for how the camera picks one):
//
//    • District tier — party-colored congressional-district fills, state
//      borders as plain outlines, a portrait pin per House member, and green
//      dots for early-voting sites while an election is running.
//    • State tier — each state tinted by its governor's party with one
//      governor portrait pin per state. District fills, representative pins
//      and voting dots are gone: at this zoom the districts are slivers and
//      435 portraits over 50 governors was a pile nobody could read.
//
//  Switching tiers never adds or removes an overlay: every tiered renderer
//  stays attached and `TieredPolygonRenderer` flips its alpha (instant, a
//  layer property) and stops drawing new tiles (`canDraw`) for the tier that's
//  off. The outgoing tier hides in one pass; the incoming tier's renderers and
//  pins come back nearest-the-viewport first and the rest a chunk per runloop
//  tick, so the switch itself stays inside a 120 Hz frame mid-pinch (measured
//  in `applyTier`'s DEBUG log).
//

import SwiftUI
import MapKit
import OSLog
#if canImport(UIKit)
import UIKit

// MARK: - MKMapView bridge

/// Wraps an `MKMapView` and feeds it the district/state geometry as overlays.
/// The heavy lifting (culling, tiling, redraw) is MapKit's; this type only
/// rebuilds overlays when the underlying data actually changes and nudges the
/// tier + camera in `updateUIView`.
struct DistrictMapRepresentable: UIViewRepresentable {
    let districtBoundaries: [MapBoundary]
    let stateBoundaries: [MapBoundary]
    let countryBoundaries: [CountryBoundary]
    /// Disputed border lines, drawn dashed on top of `countryBoundaries` at
    /// the same zoom threshold — see `DisputedBorderLoader`.
    let disputedBorders: [DisputedBorder]
    /// Every bundled world-zoom electoral-subdivision layer (UK constituencies,
    /// Canadian ridings, Dáil constituencies, Australian electorates, German
    /// Wahlkreise), each pairing its `SubdivisionBoundary` geometry with a
    /// callback that records a tap hit into `DistrictMapView`'s selection
    /// state. Built by `DistrictMapView` so a new country's map overlay is one
    /// array entry there and nothing here — the overlay build, renderer,
    /// hit-test, and change-signature all drive off this one array. Drawn on
    /// top of the country outlines at the same zoom threshold and behind the
    /// same Politica+ gate.
    let subdivisionLayers: [SubdivisionLayer]
    let partyByDistrict: [String: Party]
    let allRepresentatives: [Representative]
    /// Changes with the drawn House map's Congress or the members on it, which
    /// can change without any count changing (a new Congress is sworn in).
    let districtDataVersion: Int
    /// District keys (`DistrictMapView.districtKey`) of the user's own House
    /// members, whose pins are exempt from MapKit's collision thinning.
    let userDistrictKeys: Set<String>
    /// Early-voting sites and drop boxes to dot the district tier with. Empty
    /// outside an election window or without a lookup — see `VotingLocationStore`.
    let votingLocations: [VotingLocation]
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
    /// The early-voting site whose dot was tapped; `DistrictMapView` shows
    /// its sheet.
    @Binding var selectedVotingLocation: VotingLocation?
    @Binding var isCentered: Bool

    /// One world-zoom electoral-subdivision layer: its bundled boundaries
    /// paired with the callback that records a tap hit into `DistrictMapView`'s
    /// selection state. `handleTap` loops over `subdivisionLayers` instead of
    /// running five byte-identical per-country hit-test blocks.
    struct SubdivisionLayer {
        let boundaries: [any SubdivisionBoundary]
        let select: (any SubdivisionBoundary) -> Void
    }

    /// Every bundled world-map electoral subdivision, flattened across all
    /// per-country layers into one `SubdivisionBoundary` sequence, for the
    /// overlay build / renderer.
    var subdivisionBoundaries: [any SubdivisionBoundary] {
        subdivisionLayers.flatMap(\.boundaries)
    }

    /// The flattened count without building the flattened array — this feeds
    /// the change signature on every `updateUIView`, which SwiftUI calls far
    /// more often than the geometry changes.
    private var subdivisionBoundaryCount: Int {
        subdivisionLayers.reduce(0) { $0 + $1.boundaries.count }
    }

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
        // A political map has nothing to gain from a tilted 3D camera, and
        // overlays under perspective cost MapKit real work per frame.
        mapView.isPitchEnabled = false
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
        let overlaySignature = "\(districtDataVersion)-\(districtBoundaries.count)-\(stateBoundaries.count)-\(countryBoundaries.count)-\(disputedBorders.count)-\(subdivisionBoundaryCount)-\(partyByDistrict.count)-\(colorSchemeIsDark)-\(showWorldMap)"
        if overlaySignature != coordinator.overlaySignature {
            coordinator.overlaySignature = overlaySignature
            coordinator.rebuildOverlays(on: mapView)
        }
        coordinator.updateWorldOverlayVisibility(on: mapView)

        // Rebuild annotations only when the pinned members, the voting sites,
        // or the world map's leader pins change. The voting sites hash by id
        // so a refreshed feed with the same sites doesn't churn the pins.
        var votingHasher = Hasher()
        for location in votingLocations { votingHasher.combine(location.id) }
        let annotationSignature = "\(districtDataVersion)-\(allRepresentatives.count)-\(districtBoundaries.count)-\(stateBoundaries.count)-\(countryBoundaries.count)-\(showWorldMap)-\(userDistrictKeys.count)-\(votingHasher.finalize())"
        if annotationSignature != coordinator.annotationSignature {
            coordinator.annotationSignature = annotationSignature
            coordinator.rebuildAnnotations(on: mapView)
        }

        // A new home region (the delegation resolved, or changed) moves the
        // state-tier threshold with it.
        if recenterRegion.map(Coordinator.regionKey) != coordinator.recenterRegionKey {
            coordinator.recenterRegionKey = recenterRegion.map(Coordinator.regionKey)
            coordinator.stateTierThreshold = nil
        }
        coordinator.updateTier(on: mapView)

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
        /// `regionKey` of the `recenterRegion` the current `stateTierThreshold`
        /// was derived from.
        var recenterRegionKey: String?

        var arePinsVisible: Bool?

        /// Roles keyed by overlay identity, so `rendererFor` knows how to style
        /// each overlay MapKit asks it to draw.
        private enum Role {
            /// A district, filled with its representative's party color.
            /// District tier only.
            case districtFill(Party)
            /// A state's border — a plain outline, drawn at both tiers so the
            /// district tier still shows where one state ends.
            case stateBorder
            /// A state's flat governor-party tint (neutral grey when no
            /// governor is on record). State tier only. Deliberately not the
            /// old per-state clipped-flag bitmap — that's what made this zoom
            /// slow.
            case stateTint(Party?)
            case countryOutline(String)
            case disputedBorder
            /// Any per-country electoral subdivision outline (UK constituency,
            /// Canadian riding, Dáil constituency, Australian electorate, German
            /// Wahlkreis) — all five draw as the same thin unfilled stroke.
            case subdivisionOutline
        }
        private var overlayRoles: [ObjectIdentifier: Role] = [:]
        private var renderers: [ObjectIdentifier: MKOverlayRenderer] = [:]
        /// The renderers whose visibility depends on the tier, by tier, so a
        /// switch is one pass over exactly the renderers it affects.
        private var tieredRenderers: [MapTier: [TieredPolygonRenderer]] = [.district: [], .state: []]

        /// The country-outline and disputed-border overlays built by the last
        /// `rebuildOverlays`, held here (rather than added to the map
        /// immediately) so they can be added/removed together as the camera
        /// crosses `worldOutlineZoomThreshold` without rebuilding the geometry
        /// each time. Disputed borders are added after country outlines so
        /// they draw on top of them.
        private var countryOverlayList: [MKMultiPolygon] = []
        private var disputedBorderOverlayList: [MKPolyline] = []
        /// Every per-country electoral subdivision outline (UK constituencies,
        /// Canadian ridings, Dáil constituencies, Australian electorates, German
        /// Wahlkreise), flattened into one list and toggled with the country
        /// outlines at `worldOutlineZoomThreshold`. Added after the country
        /// outlines so they draw on top of them.
        private var subdivisionOverlayList: [MKMultiPolygon] = []
        private var worldOverlaysVisible = false

        /// Bumped whenever the desired world-overlay visibility flips, or an
        /// overlay rebuild invalidates the held lists. An in-flight incremental
        /// attach/detach (see `stepWorldOverlays`) compares this against its
        /// captured value and stops as soon as a newer toggle supersedes it, so
        /// panning quickly back and forth across `worldOutlineZoomThreshold`
        /// can't strand half the overlays on the map.
        private var worldOverlayGeneration = 0

        /// How many overlays each runloop tick attaches/detaches. Crossing the
        /// threshold touches ~1,200 overlays; adding or removing them in one
        /// synchronous main-thread pass mid-gesture drops frames, so the work is
        /// spread over several ticks instead.
        private static let worldOverlayChunkSize = 120

        /// One pin per country with a curated leader on record, built by the
        /// last `rebuildAnnotations` and held here (rather than added to the
        /// map immediately) so they can be added/removed together with the
        /// world outlines as the camera crosses `worldOutlineZoomThreshold`.
        private var leaderAnnotationList: [CountryLeaderAnnotation] = []

        /// The pins that belong to each tier, built once by `rebuildAnnotations`
        /// and attached/detached as whole lists by `applyTier`. Only one tier's
        /// pins are ever on the map.
        private var representativeAnnotationList: [RepresentativeAnnotation] = []
        private var governorAnnotationList: [GovernorAnnotation] = []
        private var votingAnnotationList: [VotingLocationAnnotation] = []

        /// The tier the map is currently drawn in. Starts at district: the map
        /// opens framed on the user's district.
        private(set) var tier: MapTier = .district
        /// Whether `applyTier` has run at least once, so the first evaluation
        /// attaches the district tier's pins even though `tier` didn't change.
        private var hasAppliedTier = false
        /// The latitude span above which the state tier begins, derived from
        /// how the user's own district frames in this view (see
        /// `MapTierPolicy.stateTierThreshold`). `nil` until it can be computed
        /// — the view needs a size first — and reset when the home region moves.
        var stateTierThreshold: CLLocationDegrees?
        /// Bumped on every tier switch. An incremental pin attach (see
        /// `attachAnnotations`) compares this against its captured value and
        /// stops as soon as a newer switch supersedes it.
        private var tierGeneration = 0
        /// How many off-screen pins each runloop tick attaches after a tier
        /// switch. Attaching all 435 representative pins in one call cost a
        /// full 120 Hz frame (8.3 ms measured in the simulator); the on-screen
        /// ones go on at once and the rest follow a tick at a time.
        private static let annotationChunkSize = 60

        fileprivate weak var hostMapView: MKMapView?

        #if DEBUG
        private static let logger = Logger(subsystem: "Sawyer.EagleEye", category: "Map")
        #endif

        init(_ parent: DistrictMapRepresentable) {
            self.parent = parent
        }

        /// Identity for an `MKCoordinateRegion`, for change detection. A pure
        /// function of its argument, so it needs no actor.
        nonisolated static func regionKey(_ region: MKCoordinateRegion) -> String {
            "\(region.center.latitude),\(region.center.longitude),\(region.span.latitudeDelta),\(region.span.longitudeDelta)"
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
            tieredRenderers = [.district: [], .state: []]
            countryOverlayList.removeAll()
            disputedBorderOverlayList.removeAll()
            subdivisionOverlayList.removeAll()
            worldOverlaysVisible = false
            // Cancel any incremental world-overlay attach/detach still in
            // flight — it captured the lists we just cleared.
            worldOverlayGeneration &+= 1

            // The polygons themselves were already built off the main thread when
            // the boundaries loaded (see `MapBoundary.fillPolygons`). Here we only
            // wrap each boundary's polygons in an `MKMultiPolygon` and hand them to
            // MapKit — no vertex copying — then add them in one batch per level.
            //
            // Everything sits above roads but below labels, so city names stay
            // crisp on top of the tints instead of being washed through them.

            // District fills, colored by party. District tier.
            var districtOverlays: [MKMultiPolygon] = []
            for boundary in parent.districtBoundaries {
                let key = DistrictMapView.districtKey(state: boundary.state, district: boundary.district)
                guard let party = parent.partyByDistrict[key],
                      !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .districtFill(party)
                districtOverlays.append(overlay)
            }
            mapView.addOverlays(districtOverlays, level: .aboveRoads)

            // State tints (state tier) under state borders (both tiers). Two
            // overlays per state rather than one whose fill is swapped: a tier
            // switch then only touches renderer alpha, never a redraw.
            var stateTintOverlays: [MKMultiPolygon] = []
            var stateBorderOverlays: [MKMultiPolygon] = []
            for boundary in parent.stateBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let tint = MKMultiPolygon(boundary.fillPolygons)
                let party = GovernorDirectory.governor(forState: boundary.state)?.party
                overlayRoles[ObjectIdentifier(tint)] = .stateTint(party)
                stateTintOverlays.append(tint)

                let border = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(border)] = .stateBorder
                stateBorderOverlays.append(border)
            }
            mapView.addOverlays(stateTintOverlays, level: .aboveRoads)
            mapView.addOverlays(stateBorderOverlays, level: .aboveRoads)

            // World country outlines, disputed border lines, and every
            // per-country electoral subdivision outline: built here but not
            // added to the map yet — `updateWorldOverlayVisibility` adds them
            // once the camera is zoomed out past `worldOutlineZoomThreshold`,
            // and only when the Politica+ world map is unlocked.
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
            // Every per-country subdivision layer, flattened — one loop instead
            // of five byte-identical copies. All draw as `.subdivisionOutline`.
            for boundary in parent.subdivisionBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .subdivisionOutline
                subdivisionOverlayList.append(overlay)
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
            worldOverlayGeneration &+= 1

            // Ordered outermost-first so that, added in sequence, each layer
            // draws over the previous one: country outlines, then the
            // constituency/riding subdivisions, then the dashed disputed-border
            // lines on top.
            var pending: [MKOverlay] = []
            pending.reserveCapacity(
                countryOverlayList.count + subdivisionOverlayList.count
                    + disputedBorderOverlayList.count
            )
            pending.append(contentsOf: countryOverlayList as [MKOverlay])
            pending.append(contentsOf: subdivisionOverlayList as [MKOverlay])
            pending.append(contentsOf: disputedBorderOverlayList as [MKOverlay])

            stepWorldOverlays(pending, from: 0, adding: shouldShow,
                              generation: worldOverlayGeneration, on: mapView)
        }

        /// Attaches (when `adding`) or detaches the world overlays
        /// `worldOverlayChunkSize` at a time, one chunk per runloop tick, then
        /// toggles the leader pins once the last chunk is done — so crossing
        /// `worldOutlineZoomThreshold` mid-gesture no longer stalls on one
        /// ~1,200-overlay `addOverlays`/`removeOverlays` call. Stops early if
        /// `worldOverlayGeneration` has moved on (the camera re-crossed the
        /// threshold, or the overlays were rebuilt); `removeOverlays` on an
        /// overlay a superseded partial add never attached is a harmless no-op.
        private func stepWorldOverlays(_ overlays: [MKOverlay], from index: Int,
                                       adding: Bool, generation: Int, on mapView: MKMapView) {
            guard generation == worldOverlayGeneration else { return }
            guard index < overlays.count else {
                if adding {
                    mapView.addAnnotations(leaderAnnotationList)
                } else {
                    mapView.removeAnnotations(leaderAnnotationList)
                }
                return
            }
            let end = min(index + Self.worldOverlayChunkSize, overlays.count)
            let chunk = Array(overlays[index..<end])
            if adding {
                mapView.addOverlays(chunk, level: .aboveLabels)
            } else {
                mapView.removeOverlays(chunk)
            }
            DispatchQueue.main.async { [weak self, weak mapView] in
                guard let self, let mapView else { return }
                self.stepWorldOverlays(overlays, from: end, adding: adding,
                                       generation: generation, on: mapView)
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let oid = ObjectIdentifier(overlay)
            if let existing = renderers[oid] { return existing }

            guard let role = overlayRoles[oid] else { return MKOverlayRenderer(overlay: overlay) }

            let renderer: MKOverlayRenderer
            switch role {
            case .districtFill(let party):
                let r = TieredPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = Self.partyUIColor(party, dark: parent.colorSchemeIsDark).withAlphaComponent(0.4)
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.5)
                r.lineWidth = 1
                r.setTierActive(tier == .district)
                tieredRenderers[.district, default: []].append(r)
                renderer = r
            case .stateBorder:
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = UIColor.label.withAlphaComponent(0.7)
                r.lineWidth = 1.5
                r.alpha = 1.0
                renderer = r
            case .stateTint(let party):
                // Flat party tint (subtler than the district fill's 0.4 — the
                // area is far larger and a governor's party is a looser signal
                // than a district's rep), or a faint neutral grey where no
                // governor is on record.
                let r = TieredPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                if let party {
                    r.fillColor = Self.partyUIColor(party, dark: parent.colorSchemeIsDark).withAlphaComponent(0.3)
                } else {
                    r.fillColor = UIColor.systemGray.withAlphaComponent(0.12)
                }
                r.strokeColor = nil
                r.lineWidth = 0
                r.setTierActive(tier == .state)
                tieredRenderers[.state, default: []].append(r)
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
            case .subdivisionOutline:
                // A thin unfilled stroke layered over a country's outline,
                // subdividing it into its electoral constituencies / ridings /
                // electorates / Wahlkreise. Every per-country subdivision layer
                // draws identically.
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.45)
                r.lineWidth = 0.75
                r.alpha = 1.0
                renderer = r
            }
            renderers[oid] = renderer
            return renderer
        }

        private static func partyUIColor(_ party: Party, dark: Bool) -> UIColor {
            UIColor(DistrictMapPalette.color(for: party, dark: dark))
        }

        // MARK: - Tiers

        /// Re-evaluates which tier the camera is in and applies a change.
        /// Called on every visible-region change (i.e. every frame of a
        /// gesture), so everything before the switch itself is a couple of
        /// comparisons.
        func updateTier(on mapView: MKMapView) {
            guard mapView.bounds.width > 0 else { return }
            let threshold = stateTierThreshold ?? computeStateTierThreshold(on: mapView)
            let span = mapView.region.span.latitudeDelta
            let next = MapTierPolicy.tier(forLatitudeSpan: span, threshold: threshold, current: tier)
            guard next != tier || !hasAppliedTier else { return }
            applyTier(next, on: mapView)
        }

        /// Derives (and caches) the state-tier threshold from how the user's
        /// district actually frames in this view — `regionThatFits` widens the
        /// requested region to the view's aspect ratio, which on a phone can
        /// nearly double the latitude span for a wide district.
        private func computeStateTierThreshold(on mapView: MKMapView) -> CLLocationDegrees {
            let frameSpan = parent.recenterRegion.map { mapView.regionThatFits($0).span.latitudeDelta }
            let threshold = MapTierPolicy.stateTierThreshold(districtFrameSpan: frameSpan)
            stateTierThreshold = threshold
            return threshold
        }

        /// Switches the drawn tier: flips the tiered renderers' visibility and
        /// swaps which held pin lists are on the map. The pins coming in fade
        /// up in `mapView(_:didAdd:)`.
        private func applyTier(_ next: MapTier, on mapView: MKMapView) {
            let previous = tier
            tier = next
            hasAppliedTier = true
            #if DEBUG
            // The switch runs mid-gesture, so its main-thread cost is the one
            // number that decides whether a pinch across the line stays
            // smooth. Read it with:
            //   xcrun simctl spawn booted log stream --predicate 'subsystem == "Sawyer.EagleEye"'
            let started = ContinuousClock.now
            let span = mapView.region.span.latitudeDelta
            let threshold = stateTierThreshold ?? .nan
            defer {
                let elapsed = ContinuousClock.now - started
                Self.logger.debug("tier \(String(describing: previous)) → \(String(describing: next)) at span \(span, format: .fixed(precision: 1))° (threshold \(threshold, format: .fixed(precision: 1))°) in \(elapsed.inMilliseconds, format: .fixed(precision: 2)) ms")
            }
            #endif

            tierGeneration &+= 1
            #if DEBUG
            var marks: [(String, ContinuousClock.Instant)] = [("start", .now)]
            defer {
                let steps = zip(marks, marks.dropFirst()).map { "\($1.0) \(String(format: "%.2f", ($1.1 - $0.1).inMilliseconds))" }
                Self.logger.debug("  tier steps (ms): \(steps.joined(separator: ", "))")
            }
            #endif

            // Hiding a renderer is cheap (437 measured under 1 ms); showing
            // one is not — MapKit measured ~13 µs per renderer coming back,
            // 5.5 ms for all the districts at once. So the outgoing tier
            // hides in one pass, and the incoming tier comes back nearest-
            // the-viewport first with the rest spread over following ticks.
            for renderer in tieredRenderers[previous, default: []] where previous != next {
                renderer.setTierActive(false)
            }
            let incoming = tieredRenderers[next, default: []]
            if previous != next {
                activateRenderers(incoming, on: mapView)
            } else {
                for renderer in incoming { renderer.setTierActive(true) }
            }
            #if DEBUG
            marks.append(("renderers", .now))
            #endif

            // Detach the outgoing tier's pins before attaching the incoming
            // ones so MapKit never has both sets to lay out at once. Removing
            // a pin a superseded partial attach never added is a harmless no-op.
            if previous != next {
                mapView.removeAnnotations(annotations(for: previous))
            }
            #if DEBUG
            marks.append(("remove pins", .now))
            #endif
            attachAnnotations(annotations(for: next), on: mapView)
            #if DEBUG
            marks.append(("attach pins", .now))
            #endif
        }

        /// How many renderers a tier switch brings back synchronously. Each
        /// one MapKit re-shows costs ~13 µs; at the state→district crossing
        /// well over a hundred districts touch the viewport.
        private static let immediateActivationLimit = 40

        /// Shows a tier's renderers: the ones nearest the middle of the
        /// viewport immediately (up to `immediateActivationLimit`), the rest
        /// in chunks on the runloop ticks that follow — the next few frames,
        /// faster than a pan can reach them. Each renderer is also marked for
        /// display, since tiles requested while it was off were skipped.
        /// Stops if the tier switches again first; the outgoing pass of that
        /// switch hides whatever this one had shown.
        private func activateRenderers(_ renderers: [TieredPolygonRenderer], on mapView: MKMapView) {
            let visible = mapView.visibleMapRect
            let center = MKMapPoint(x: visible.midX, y: visible.midY)
            func distance(_ renderer: TieredPolygonRenderer) -> Double {
                let box = renderer.overlay.boundingMapRect
                let dx = box.midX - center.x
                let dy = box.midY - center.y
                return dx * dx + dy * dy
            }
            var onScreen: [TieredPolygonRenderer] = []
            var offScreen: [TieredPolygonRenderer] = []
            for renderer in renderers {
                if renderer.overlay.boundingMapRect.intersects(visible) {
                    onScreen.append(renderer)
                } else {
                    offScreen.append(renderer)
                }
            }
            onScreen.sort { distance($0) < distance($1) }
            let immediate = onScreen.prefix(Self.immediateActivationLimit)
            for renderer in immediate {
                renderer.setTierActive(true)
                renderer.setNeedsDisplay()
            }
            let deferred = Array(onScreen.dropFirst(Self.immediateActivationLimit)) + offScreen
            stepActivation(deferred, from: 0, generation: tierGeneration)
        }

        private func stepActivation(_ renderers: [TieredPolygonRenderer], from index: Int, generation: Int) {
            guard generation == tierGeneration, index < renderers.count else { return }
            let end = min(index + Self.annotationChunkSize, renderers.count)
            for renderer in renderers[index..<end] {
                renderer.setTierActive(true)
                renderer.setNeedsDisplay()
            }
            DispatchQueue.main.async { [weak self] in
                self?.stepActivation(renderers, from: end, generation: generation)
            }
        }

        /// Attaches a tier's pins: the ones inside (or just beyond) the visible
        /// region immediately, so the switch is visible this frame, then the
        /// rest `annotationChunkSize` per runloop tick, so the main thread is
        /// never blocked on one 400-pin `addAnnotations` mid-gesture.
        private func attachAnnotations(_ annotations: [MKAnnotation], on mapView: MKMapView) {
            let visible = mapView.visibleMapRect
            let nearby = visible.insetBy(dx: -visible.width * 0.5, dy: -visible.height * 0.5)
            var near: [MKAnnotation] = []
            var far: [MKAnnotation] = []
            for annotation in annotations {
                if nearby.contains(MKMapPoint(annotation.coordinate)) {
                    near.append(annotation)
                } else {
                    far.append(annotation)
                }
            }
            mapView.addAnnotations(near)
            stepAnnotations(far, from: 0, generation: tierGeneration, on: mapView)
        }

        private func stepAnnotations(_ annotations: [MKAnnotation], from index: Int,
                                     generation: Int, on mapView: MKMapView) {
            guard generation == tierGeneration, index < annotations.count else { return }
            let end = min(index + Self.annotationChunkSize, annotations.count)
            mapView.addAnnotations(Array(annotations[index..<end]))
            DispatchQueue.main.async { [weak self, weak mapView] in
                guard let self, let mapView else { return }
                self.stepAnnotations(annotations, from: end, generation: generation, on: mapView)
            }
        }

        /// The pins a tier owns. The voting dots ride with the district tier:
        /// at state zoom a county's sites collapse to one green smudge.
        private func annotations(for tier: MapTier) -> [MKAnnotation] {
            switch tier {
            case .district:
                return (representativeAnnotationList as [MKAnnotation]) + (votingAnnotationList as [MKAnnotation])
            case .state:
                return governorAnnotationList
            }
        }

        // MARK: - Annotations

        /// Applies the "hide pins" toolbar toggle to the people pins. Voting
        /// dots aren't people and stay put — the toggle is about portraits.
        func updateAnnotationVisibility(on mapView: MKMapView) {
            let shouldShow = parent.showIcons

            // Only run the animation block if the visibility state actually needs to change
            guard shouldShow != arePinsVisible else { return }
            arePinsVisible = shouldShow

            UIView.animate(withDuration: 0.25) {
                for annotation in mapView.annotations {
                    if annotation is MKUserLocation || annotation is VotingLocationAnnotation { continue }
                    mapView.view(for: annotation)?.alpha = shouldShow ? 1.0 : 0.0
                }
            }

            // Now that the pins are visible, kick off the portrait fetches that
            // were deferred while hidden.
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
            representativeAnnotationList.removeAll()
            governorAnnotationList.removeAll()
            votingAnnotationList.removeAll()
            hasAppliedTier = false
            tierGeneration &+= 1

            // Every House member, pinned at the district's middle. Districts
            // are indexed by key first: the old member-by-member linear search
            // was 435 × 437 key builds on the main thread.
            var districtByKey: [String: MapBoundary] = [:]
            for boundary in parent.districtBoundaries {
                districtByKey[DistrictMapView.districtKey(state: boundary.state, district: boundary.district)] = boundary
            }
            for rep in parent.allRepresentatives {
                let key = DistrictMapView.districtKey(state: rep.state, district: rep.district)
                guard let boundary = districtByKey[key] else { continue }
                representativeAnnotationList.append(RepresentativeAnnotation(
                    representative: rep,
                    coordinate: boundary.centroid,
                    isUserRepresentative: parent.userDistrictKeys.contains(key)
                ))
            }

            // One governor pin per state, at the state's centroid. State tier.
            for boundary in parent.stateBoundaries {
                guard let governor = GovernorDirectory.governor(forState: boundary.state) else { continue }
                governorAnnotationList.append(GovernorAnnotation(governor: governor, coordinate: boundary.centroid))
            }

            // One dot per early-voting site / drop box with a coordinate.
            // District tier.
            votingAnnotationList = parent.votingLocations.compactMap(VotingLocationAnnotation.init(location:))

            // The current tier's pins go on now (or on the next `updateTier`
            // if the view has no size yet).
            if mapView.bounds.width > 0 {
                applyTier(tier, on: mapView)
            }

            // Country-leader pins for the Politica+ world map. Parked for this
            // release along with the rest of the other-countries layer (owner,
            // 2026-10-20): the world overlay is switched off in
            // `DistrictMapView.showWorldMap`, and this block stays off even if
            // that flips back on until the leader pins get their own pass.
            // guard parent.showWorldMap else { return }
            // for boundary in parent.countryBoundaries {
            //     guard let leader = CountryLeaderDirectory.leader(forCountryID: boundary.id) else { continue }
            //     leaderAnnotationList.append(CountryLeaderAnnotation(leader: leader, coordinate: boundary.centroid))
            // }
            // if worldOverlaysVisible {
            //     mapView.addAnnotations(leaderAnnotationList)
            // }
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

            if let votingAnnotation = annotation as? VotingLocationAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: VotingSiteAnnotationView.reuseIdentifier)
                    as? VotingSiteAnnotationView
                    ?? VotingSiteAnnotationView(annotation: annotation, reuseIdentifier: VotingSiteAnnotationView.reuseIdentifier)
                view.annotation = annotation
                view.configure(with: votingAnnotation.location)
                view.alpha = 1.0
                return view
            }

            if let governorAnnotation = annotation as? GovernorAnnotation {
                return portraitView(for: annotation, on: mapView) {
                    $0.configure(with: governorAnnotation.governor)
                }
            }

            guard let rep = annotation as? RepresentativeAnnotation else { return nil }
            return portraitView(for: annotation, on: mapView) {
                $0.configure(with: rep.representative, isUserRepresentative: rep.isUserRepresentative)
            }
        }

        /// Dequeues (or builds) a `RepresentativePortraitAnnotationView`, runs
        /// `configure` on it, and applies the current `showIcons` alpha —
        /// kicking off the deferred portrait fetch only when the pins are
        /// actually visible. Shared by the representative and governor pins,
        /// which render identically.
        private func portraitView(
            for annotation: MKAnnotation,
            on mapView: MKMapView,
            configure: (RepresentativePortraitAnnotationView) -> Void
        ) -> RepresentativePortraitAnnotationView {
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: RepresentativePortraitAnnotationView.reuseIdentifier)
                as? RepresentativePortraitAnnotationView
                ?? RepresentativePortraitAnnotationView(annotation: annotation, reuseIdentifier: RepresentativePortraitAnnotationView.reuseIdentifier)
            view.annotation = annotation
            configure(view)

            let shouldShow = parent.showIcons
            view.alpha = shouldShow ? 1.0 : 0.0
            if shouldShow { view.loadImageIfNeeded() }

            return view
        }

        /// Fades a tier's incoming pins up from nothing, so a tier switch reads
        /// as a crossfade rather than a pop. Views MapKit recycles into place
        /// while panning fade the same way, which is fine — they're arriving.
        func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView]) {
            let fading = views.filter { view in
                guard !(view.annotation is MKUserLocation) else { return false }
                // Respect the "hide pins" toggle: those stay at 0.
                if view is RepresentativePortraitAnnotationView, !parent.showIcons { return false }
                return true
            }
            guard !fading.isEmpty else { return }
            for view in fading { view.alpha = 0 }
            UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
                for view in fading { view.alpha = 1 }
            }
        }

        /// A tapped voting dot opens the site's sheet. The dot is deselected
        /// straight away so MapKit draws no selection state and the same dot
        /// can be tapped again after the sheet closes.
        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let annotation = view.annotation as? VotingLocationAnnotation else { return }
            mapView.deselectAnnotation(annotation, animated: false)
            parent.selectedVotingLocation = annotation.location
        }

        // MARK: - Camera

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            updateCenteredState(for: mapView.region)
            updateTier(on: mapView)
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            updateAnnotationVisibility(on: mapView)
            updateWorldOverlayVisibility(on: mapView)
            updateTier(on: mapView)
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
                // An electoral subdivision (UK constituency, Canadian riding,
                // Dáil constituency, Australian electorate, German Wahlkreis) is
                // far smaller than its country's outline, so a hit there is the
                // more specific answer — test every subdivision layer first and
                // only fall through to the country outlines on a miss.
                for layer in parent.subdivisionLayers {
                    if let hit = layer.boundaries.first(where: { boundary in
                        boundary.boundingBox.contains(tapMapPoint) && boundary.contains(coordinate)
                    }) {
                        layer.select(hit)
                        return
                    }
                }
                parent.selectedCountry = parent.countryBoundaries.first { boundary in
                    guard boundary.boundingBox.contains(tapMapPoint) else { return false }
                    return boundary.contains(coordinate)
                }
                return
            }

            // In the state tier the districts aren't drawn and are slivers
            // anyway: a tap selects the whole state, opening `StateDetailSheet`.
            // Same bounding-box-then-raycast fast path as the district hit-test.
            if tier == .state {
                parent.selectedState = parent.stateBoundaries.first { boundary in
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

        /// A tap on a voting dot belongs to MapKit — it selects the dot, which
        /// opens the site's sheet — and must not also open the district sheet
        /// underneath. Portrait pins deliberately still fall through: tapping
        /// a representative opens their district's sheet.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            var depth = 0
            while let current = view, depth < 8 {
                if current is VotingSiteAnnotationView { return false }
                view = current.superview
                depth += 1
            }
            return true
        }
    }
}

#if DEBUG
private extension Duration {
    var inMilliseconds: Double {
        let parts = components
        return Double(parts.seconds) * 1_000 + Double(parts.attoseconds) / 1e15
    }
}
#endif

// MARK: - Tiered renderer

/// An `MKMultiPolygonRenderer` that belongs to one map tier. Switching tiers
/// flips `setTierActive`, which hides the renderer instantly through its
/// `alpha` (a layer property — no redraw) and, via `canDraw`, stops MapKit
/// rasterizing fresh tiles for it while it's off. The coordinator marks a
/// re-activated renderer for display (`activateRenderers`) so tiles skipped
/// while it was off are drawn again — spread over ticks, since 437 at once
/// cost most of a frame.
final class TieredPolygonRenderer: MKMultiPolygonRenderer {
    private(set) var isTierActive = true

    func setTierActive(_ active: Bool) {
        guard active != isTierActive else { return }
        isTierActive = active
        alpha = active ? 1 : 0
    }

    override func canDraw(_ mapRect: MKMapRect, zoomScale: MKZoomScale) -> Bool {
        isTierActive && super.canDraw(mapRect, zoomScale: zoomScale)
    }
}

#endif
