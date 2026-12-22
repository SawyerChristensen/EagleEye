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
//  stays attached, and the two tiers' fills crossfade through
//  `TieredPolygonRenderer`'s alpha, set once per renderer inside an animation
//  block so MapKit animates it on its own render loop. A faded-out renderer
//  stops drawing new tiles (`canDraw`). The pins fade out, come off the map a
//  slice per frame, and the incoming tier's fade in, so neither the switch nor
//  the swap blows a 120 Hz frame mid-pinch (measured in the DEBUG log, see
//  `applyTier`).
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
            /// States' flat governor-party tint (neutral grey when no
            /// governor is on record), batched by party. State tier only.
            /// Deliberately not the old per-state clipped-flag bitmap —
            /// that's what made this zoom slow.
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
            lateRenderers.removeAll()
            countryOverlayList.removeAll()
            disputedBorderOverlayList.removeAll()
            subdivisionOverlayList.removeAll()
            worldOverlaysVisible = false
            // Cancel any incremental world-overlay attach/detach still in
            // flight — it captured the lists we just cleared.
            worldOverlayGeneration &+= 1

            // The polygons themselves were already built off the main thread when
            // the boundaries loaded (see `MapBoundary.fillPolygons`). Here we only
            // wrap them in `MKMultiPolygon`s and hand those to MapKit — no vertex
            // copying — then add them in one batch per layer.
            //
            // Everything sits above roads but below labels, so city names stay
            // crisp on top of the tints instead of being washed through them.

            // District fills, colored by party. District tier. One overlay per
            // district: their outlines are stroked, which batching would
            // lighten wherever two districts of a batch meet (see
            // `OverlayBatcher`).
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
            // layers rather than one whose fill is swapped: a tier switch then
            // only touches renderer alpha, never a redraw. The tints are only
            // filled, so they're batched by the governor's party: a handful of
            // overlays instead of 52. The borders, stroked, stay one per state.
            var tintBatches = OverlayBatcher<Party?>()
            var stateBorderOverlays: [MKMultiPolygon] = []
            for boundary in parent.stateBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let party = GovernorDirectory.governor(forState: boundary.state)?.party
                tintBatches.add(boundary.fillPolygons, to: party, alone: !boundary.isSimple)

                let border = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(border)] = .stateBorder
                stateBorderOverlays.append(border)
            }
            let stateTintOverlays = tintBatches.overlays().map { party, overlay in
                overlayRoles[ObjectIdentifier(overlay)] = .stateTint(party)
                return overlay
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
                r.fillColor = fixedColor(Self.partyUIColor(party, dark: parent.colorSchemeIsDark).withAlphaComponent(0.4))
                r.strokeColor = fixedColor(UIColor.secondaryLabel.withAlphaComponent(0.5))
                r.lineWidth = 1
                prepare(r, for: .district)
                tieredRenderers[.district, default: []].append(r)
                renderer = r
            case .stateBorder:
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = fixedColor(UIColor.label.withAlphaComponent(0.7))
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
                    r.fillColor = fixedColor(Self.partyUIColor(party, dark: parent.colorSchemeIsDark).withAlphaComponent(0.3))
                } else {
                    r.fillColor = fixedColor(UIColor.systemGray.withAlphaComponent(0.12))
                }
                r.strokeColor = nil
                r.lineWidth = 0
                prepare(r, for: .state)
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
                r.strokeColor = fixedColor(UIColor.secondaryLabel.withAlphaComponent(0.6))
                r.lineWidth = 1
                r.alpha = 1.0
                renderer = r
            case .disputedBorder:
                // Dashed, mirroring how Google Maps distinguishes contested
                // borders from settled ones.
                let r = MKPolylineRenderer(polyline: overlay as! MKPolyline)
                r.strokeColor = fixedColor(UIColor.systemOrange.withAlphaComponent(0.85))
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
                r.strokeColor = fixedColor(UIColor.secondaryLabel.withAlphaComponent(0.45))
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

        /// `color` resolved for the map's current light/dark appearance. A
        /// renderer re-reads its colors on every property change (each
        /// `alpha` step of a crossfade checks them up to three times), and a
        /// dynamic system color re-resolves against the trait collection on
        /// every read, which profiled as most of the cost. The overlays are
        /// rebuilt whenever the appearance changes, so a fixed color is
        /// never stale.
        private func fixedColor(_ color: UIColor) -> UIColor {
            color.resolvedColor(with: UITraitCollection(userInterfaceStyle: parent.colorSchemeIsDark ? .dark : .light))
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

        /// Switches the drawn tier. Nothing pops: the fills crossfade from one
        /// tier to the other (`beginCrossfade`), and the outgoing pins fade
        /// out before the incoming ones fade in (`swapPins`).
        private func applyTier(_ next: MapTier, on mapView: MKMapView) {
            let previous = tier
            let isFirstEvaluation = !hasAppliedTier
            tier = next
            hasAppliedTier = true
            tierGeneration &+= 1
            #if DEBUG
            // The switch runs mid-gesture, so its main-thread cost (and the
            // pin swap's, logged when it lands) is what decides whether a
            // pinch across the line stays smooth. Read it with:
            //   xcrun simctl spawn booted log stream --predicate 'subsystem == "Sawyer.EagleEye"'
            let started = ContinuousClock.now
            let span = mapView.region.span.latitudeDelta
            let threshold = stateTierThreshold ?? .nan
            defer {
                let elapsed = ContinuousClock.now - started
                Self.logger.debug("tier \(String(describing: previous)) → \(String(describing: next)) at span \(span, format: .fixed(precision: 1))° (threshold \(threshold, format: .fixed(precision: 1))°) in \(elapsed.inMilliseconds, format: .fixed(precision: 2)) ms")
            }
            #endif

            guard previous != next else {
                // The same tier again (its pins were rebuilt, or this is the
                // first evaluation): just make sure its pins are on.
                attachAnnotations(annotations(for: next), on: mapView)
                return
            }
            // A map that opens (or rebuilds) already zoomed out starts in the
            // state tier rather than fading into it.
            beginCrossfade(from: previous, to: next, animated: !isFirstEvaluation, on: mapView)
            swapPins(from: previous, to: next, on: mapView)
        }

        // MARK: - Crossfade

        /// How long a tier's pins take to fade out before they come off the
        /// map.
        private static let pinFadeOutDuration: TimeInterval = 0.15
        /// How long an arriving pin takes to fade in (`mapView(_:didAdd:)`).
        private static let pinFadeInDuration: TimeInterval = 0.2
        /// How long the fills take to crossfade from one tier to the other:
        /// the pins' fade-out and fade-in back to back, so fills and pins
        /// settle together.
        private static let crossfadeDuration: TimeInterval = pinFadeOutDuration + pinFadeInDuration

        /// When the fill crossfade in flight lands. A renderer MapKit creates
        /// for the incoming tier before then (an overlay coming into view for
        /// the first time) fades in over what's left of it.
        private var crossfadeEnd: CFTimeInterval = 0
        /// Bumped by every crossfade, so a finished one only stops the
        /// outgoing tier drawing if no newer crossfade has turned it around.
        private var crossfadeGeneration = 0
        /// Renderers MapKit created mid-crossfade for the incoming tier,
        /// waiting one runloop turn (until MapKit has wired them up) to fade
        /// in with the rest. Each with the tier it belongs to.
        private var lateRenderers: [(renderer: TieredPolygonRenderer, tier: MapTier)] = []

        /// Crossfades the fills from `previous`'s renderers to `next`'s.
        /// Inside an animation block MapKit animates a renderer's alpha
        /// itself, on its own render loop: one cheap call per renderer here
        /// and nothing per frame. (Outside one, every alpha change rebuilds
        /// that overlay's vector data: stepping the fade a frame at a time
        /// from here cost 1.3–4 ms a frame.) Not `animated`, the fills jump
        /// straight to `next`.
        private func beginCrossfade(from previous: MapTier, to next: MapTier, animated: Bool, on mapView: MKMapView) {
            #if DEBUG
            let started = ContinuousClock.now
            #endif
            crossfadeGeneration &+= 1
            let generation = crossfadeGeneration
            let duration = animated ? Self.crossfadeDuration : 0
            crossfadeEnd = CACurrentMediaTime() + duration
            let outgoing = tieredRenderers[previous, default: []]
            let incoming = tieredRenderers[next, default: []]
            fade(in: incoming, out: outgoing, over: duration)
            #if DEBUG
            let elapsed = ContinuousClock.now - started
            Self.logger.debug("  fills: \(incoming.count + outgoing.count) renderers in \(elapsed.inMilliseconds, format: .fixed(precision: 2)) ms")
            #endif

            // Once the outgoing tier is clear, MapKit stops drawing its tiles.
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
                guard let self, generation == self.crossfadeGeneration else { return }
                for renderer in self.tieredRenderers[previous, default: []] {
                    renderer.stopDrawing()
                }
            }
        }

        private func fade(in shown: [TieredPolygonRenderer], out hidden: [TieredPolygonRenderer], over duration: TimeInterval) {
            let changes = {
                for renderer in hidden { renderer.fadeOut() }
                for renderer in shown { renderer.fadeIn() }
            }
            guard duration > 0 else {
                changes()
                return
            }
            UIView.animate(withDuration: duration, delay: 0,
                           options: [.curveEaseInOut, .allowUserInteraction, .beginFromCurrentState],
                           animations: changes)
        }

        /// Sets up a renderer MapKit just asked for: shown if its tier is the
        /// one drawn, hidden otherwise. One for the incoming tier mid-
        /// crossfade starts hidden and fades in with the rest.
        private func prepare(_ renderer: TieredPolygonRenderer, for rendererTier: MapTier) {
            guard rendererTier == tier, CACurrentMediaTime() < crossfadeEnd else {
                renderer.start(shown: rendererTier == tier)
                return
            }
            renderer.start(shown: false)
            lateRenderers.append((renderer, rendererTier))
            guard lateRenderers.count == 1 else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let late = self.lateRenderers
                self.lateRenderers.removeAll()
                // Still the drawn tier? A newer crossfade the other way
                // leaves them hidden, which is where they already are.
                let shown = late.filter { $0.tier == self.tier }.map(\.renderer)
                guard !shown.isEmpty else { return }
                let remaining = self.crossfadeEnd - CACurrentMediaTime()
                self.fade(in: shown, out: [], over: max(remaining, Self.pinFadeInDuration))
            }
        }

        // MARK: - Pins

        /// The tier pins on the map right now, so a swap only touches pins
        /// that are actually on, and a reversed swap can tell which of its
        /// pins are still there.
        private var attachedPins: Set<ObjectIdentifier> = []

        /// How many outgoing pins that have a view come off the map per frame.
        /// Taking a pin's view out of the map is what removal costs: a whole
        /// tier at once was 7–11 ms, a dropped frame mid-pinch. Pins without
        /// a view come off together, almost free.
        private static let pinViewRemovalsPerFrame = 24

        /// Swaps the pins between tiers: the outgoing tier's visible pins fade
        /// out, then come off the map, and only then do the incoming pins go
        /// on, fading in through `mapView(_:didAdd:)`. One set at a time, so
        /// MapKit never lays out (or collision-thins) both at once.
        private func swapPins(from previous: MapTier, to next: MapTier, on mapView: MKMapView) {
            let outgoing = annotations(for: previous)
            let visible = mapView.visibleMapRect
            let nearby = visible.insetBy(dx: -visible.width * 0.5, dy: -visible.height * 0.5)
            var fading: [MKAnnotationView] = []
            for annotation in outgoing
            where attachedPins.contains(ObjectIdentifier(annotation)) && nearby.contains(MKMapPoint(annotation.coordinate)) {
                if let view = mapView.view(for: annotation), view.alpha > 0 {
                    fading.append(view)
                }
            }

            let generation = tierGeneration
            let finish = { [weak self, weak mapView] in
                // A newer switch (or a pin rebuild) has moved the generation
                // on: it decides what's on the map now.
                guard let self, let mapView, generation == self.tierGeneration else { return }
                self.replacePins(outgoing, with: next, generation: generation, on: mapView)
            }
            guard !fading.isEmpty else {
                finish()
                return
            }
            UIView.animate(withDuration: Self.pinFadeOutDuration, delay: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseIn]) {
                for view in fading { view.alpha = 0 }
            } completion: { _ in
                finish()
            }
        }

        /// Takes the (now invisible) outgoing pins off the map, the ones with
        /// a view `pinViewRemovalsPerFrame` a frame, then attaches `next`'s.
        private func replacePins(_ outgoing: [MKAnnotation], with next: MapTier, generation: Int, on mapView: MKMapView) {
            #if DEBUG
            let started = ContinuousClock.now
            var worstFrame: Duration = .zero
            var frames = 0
            #endif
            var withViews: [MKAnnotation] = []
            var withoutViews: [MKAnnotation] = []
            for annotation in outgoing where attachedPins.contains(ObjectIdentifier(annotation)) {
                if mapView.view(for: annotation) != nil {
                    withViews.append(annotation)
                } else {
                    withoutViews.append(annotation)
                }
            }
            detachAnnotations(withoutViews, from: mapView)
            #if DEBUG
            let firstPass = ContinuousClock.now - started
            #endif

            var index = 0
            let step = { [weak self, weak mapView] () -> Bool in
                guard let self, let mapView, generation == self.tierGeneration else { return false }
                #if DEBUG
                let frameStarted = ContinuousClock.now
                defer {
                    worstFrame = max(worstFrame, ContinuousClock.now - frameStarted)
                    frames += 1
                }
                #endif
                let end = min(index + Self.pinViewRemovalsPerFrame, withViews.count)
                self.detachAnnotations(Array(withViews[index..<end]), from: mapView)
                index = end
                guard index == withViews.count else { return true }
                self.attachAnnotations(self.annotations(for: next), on: mapView)
                #if DEBUG
                Self.logger.debug("  pins → \(String(describing: next)): \(withoutViews.count) without views in \(firstPass.inMilliseconds, format: .fixed(precision: 2)) ms, \(withViews.count) with views over \(frames + 1) frames (worst \(max(worstFrame, ContinuousClock.now - frameStarted).inMilliseconds, format: .fixed(precision: 2)) ms, incoming attach included)")
                #endif
                return false
            }
            if withViews.isEmpty {
                _ = step()
            } else {
                FrameLoop.run(step)
            }
        }

        /// Attaches a tier's pins: the ones inside (or just beyond) the visible
        /// region immediately, so the switch is visible this frame, then the
        /// rest `annotationChunkSize` per runloop tick, so the main thread is
        /// never blocked on one 400-pin `addAnnotations` mid-gesture. Pins
        /// still on the map from a swap this one reversed aren't added twice;
        /// they fade back up from wherever their fade-out had got to.
        private func attachAnnotations(_ annotations: [MKAnnotation], on mapView: MKMapView) {
            let visible = mapView.visibleMapRect
            let nearby = visible.insetBy(dx: -visible.width * 0.5, dy: -visible.height * 0.5)
            var near: [MKAnnotation] = []
            var far: [MKAnnotation] = []
            var returning: [MKAnnotationView] = []
            for annotation in annotations {
                if attachedPins.contains(ObjectIdentifier(annotation)) {
                    if let view = mapView.view(for: annotation) {
                        returning.append(view)
                    }
                } else if nearby.contains(MKMapPoint(annotation.coordinate)) {
                    near.append(annotation)
                } else {
                    far.append(annotation)
                }
            }
            if !returning.isEmpty {
                UIView.animate(withDuration: Self.pinFadeInDuration, delay: 0,
                               options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                    for view in returning { view.alpha = self.restingAlpha(for: view) }
                }
            }
            add(near, to: mapView)
            stepAnnotations(far, from: 0, generation: tierGeneration, on: mapView)
        }

        private func stepAnnotations(_ annotations: [MKAnnotation], from index: Int,
                                     generation: Int, on mapView: MKMapView) {
            guard generation == tierGeneration, index < annotations.count else { return }
            let end = min(index + Self.annotationChunkSize, annotations.count)
            add(Array(annotations[index..<end]), to: mapView)
            DispatchQueue.main.async { [weak self, weak mapView] in
                guard let self, let mapView else { return }
                self.stepAnnotations(annotations, from: end, generation: generation, on: mapView)
            }
        }

        private func add(_ annotations: [MKAnnotation], to mapView: MKMapView) {
            guard !annotations.isEmpty else { return }
            mapView.addAnnotations(annotations)
            for annotation in annotations {
                attachedPins.insert(ObjectIdentifier(annotation))
            }
        }

        /// Takes whichever of `annotations` are on the map off it.
        private func detachAnnotations(_ annotations: [MKAnnotation], from mapView: MKMapView) {
            var attached: [MKAnnotation] = []
            for annotation in annotations where attachedPins.remove(ObjectIdentifier(annotation)) != nil {
                attached.append(annotation)
            }
            if !attached.isEmpty {
                mapView.removeAnnotations(attached)
            }
        }

        /// Whether a pin belongs to the tier being drawn. An outgoing tier's
        /// pins stay on the map while they fade out; nothing may bring them
        /// back up in that time.
        private func belongsToCurrentTier(_ annotation: MKAnnotation) -> Bool {
            switch annotation {
            case is GovernorAnnotation:
                return tier == .state
            case is RepresentativeAnnotation, is VotingLocationAnnotation:
                return tier == .district
            default:
                return true
            }
        }

        /// The alpha a pin rests at: portraits honor the "hide pins" toggle,
        /// voting dots always show.
        private func restingAlpha(for view: MKAnnotationView) -> CGFloat {
            view is RepresentativePortraitAnnotationView && !parent.showIcons ? 0 : 1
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
                    // An outgoing tier's pins, still fading out, stay down.
                    guard self.belongsToCurrentTier(annotation) else { continue }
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
            attachedPins.removeAll()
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
            var fading: [MKAnnotationView] = []
            for view in views {
                guard let annotation = view.annotation, !(annotation is MKUserLocation) else { continue }
                // An outgoing tier's pin panned into view while the tier
                // fades out stays invisible until it comes off the map.
                guard belongsToCurrentTier(annotation) else {
                    view.alpha = 0
                    continue
                }
                // Respect the "hide pins" toggle: those stay at 0.
                if view is RepresentativePortraitAnnotationView, !parent.showIcons { continue }
                fading.append(view)
            }
            guard !fading.isEmpty else { return }
            for view in fading { view.alpha = 0 }
            UIView.animate(withDuration: Self.pinFadeInDuration, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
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

/// An `MKMultiPolygonRenderer` that belongs to one map tier. The coordinator
/// crossfades the tiers with `fadeIn`/`fadeOut` inside an animation block,
/// which MapKit animates itself. Once a renderer has faded out, `stopDrawing`
/// makes `canDraw` refuse new tiles for it; coming back marks it for display,
/// since tiles requested while it was off were skipped.
final class TieredPolygonRenderer: MKMultiPolygonRenderer {
    /// Whether MapKit may draw tiles for it: off only once its tier is
    /// hidden and its fade-out has finished.
    private(set) var isDrawing = true

    /// Sets up a freshly made renderer, shown or hidden, without animation.
    func start(shown: Bool) {
        isDrawing = shown
        alpha = shown ? 1 : 0
    }

    func fadeIn() {
        if !isDrawing {
            isDrawing = true
            setNeedsDisplay()
        }
        if alpha != 1 { alpha = 1 }
    }

    func fadeOut() {
        if alpha != 0 { alpha = 0 }
    }

    /// Stops MapKit drawing tiles for a renderer that has faded out.
    func stopDrawing() {
        guard alpha == 0 else { return }
        isDrawing = false
    }

    override func canDraw(_ mapRect: MKMapRect, zoomScale: MKZoomScale) -> Bool {
        isDrawing && super.canDraw(mapRect, zoomScale: zoomScale)
    }
}

// MARK: - Frame loop

/// Calls `step` once a display frame until it returns false, so a batch of
/// main-thread work lands a bounded slice per frame instead of in one hitch.
/// The display link keeps the loop alive until then.
private final class FrameLoop: NSObject {
    private let step: () -> Bool
    private var link: CADisplayLink?

    static func run(_ step: @escaping () -> Bool) {
        let loop = FrameLoop(step: step)
        let link = CADisplayLink(target: loop, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        loop.link = link
    }

    private init(step: @escaping () -> Bool) {
        self.step = step
    }

    @objc private func tick() {
        guard !step() else { return }
        link?.invalidate()
        link = nil
    }
}

#endif
