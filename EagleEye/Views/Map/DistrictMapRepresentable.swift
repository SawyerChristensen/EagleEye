//
//  DistrictMapRepresentable.swift
//  EagleEye
//
//  The `UIViewRepresentable` that bridges an `MKMapView` into the "Map" tab,
//  plus its `Coordinator` (overlay/annotation rebuilds, camera bounds, tap
//  hit-testing). The `DistrictMapView` SwiftUI screen that drives it lives in
//  `DistrictMapView.swift`.
//

import SwiftUI
import MapKit
#if canImport(UIKit)
import UIKit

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
    /// overlay build / renderer / change-signature.
    var subdivisionBoundaries: [any SubdivisionBoundary] {
        subdivisionLayers.flatMap(\.boundaries)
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
        let overlaySignature = "\(districtBoundaries.count)-\(stateBoundaries.count)-\(countryBoundaries.count)-\(disputedBorders.count)-\(subdivisionBoundaries.count)-\(partyByDistrict.count)-\(colorSchemeIsDark)-\(showWorldMap)"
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
        coordinator.updateGovernorVisibility(on: mapView)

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
            /// A state polygon shown at `stateZoomThreshold`: a bordered outline
            /// filled with a flat tint of its governor's party, or a neutral
            /// grey when no governor is on record. Deliberately not the old
            /// per-state clipped-flag bitmap — that's what made this zoom slow.
            case stateOutline(Party?)
            case countryOutline(String)
            case disputedBorder
            /// Any per-country electoral subdivision outline (UK constituency,
            /// Canadian riding, Dáil constituency, Australian electorate, German
            /// Wahlkreis) — all five draw as the same thin unfilled stroke.
            case subdivisionOutline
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

        /// One pin per state with a governor on record, built by the last
        /// `rebuildAnnotations` and toggled by `updateGovernorVisibility` as the
        /// camera crosses `stateZoomThreshold` — the same held-list pattern as
        /// `leaderAnnotationList`.
        private var governorAnnotationList: [GovernorAnnotation] = []
        private var governorsVisible = false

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
            subdivisionOverlayList.removeAll()
            worldOverlaysVisible = false
            // Cancel any incremental world-overlay attach/detach still in
            // flight — it captured the lists we just cleared.
            worldOverlayGeneration &+= 1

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

            // State outlines, one overlay per state, each filled with a flat
            // tint of its governor's party (neutral grey when unknown) so the
            // state tier reads as a partisan map rather than bare borders.
            var stateOverlays: [MKMultiPolygon] = []
            for boundary in parent.stateBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                let party = GovernorDirectory.governor(forState: boundary.state)?.party
                overlayRoles[ObjectIdentifier(overlay)] = .stateOutline(party)
                stateOverlays.append(overlay)
            }
            mapView.addOverlays(stateOverlays, level: .aboveLabels)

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
            case .stateOutline(let party):
                // Flat party tint (subtler than the district fill's 0.4 — the
                // area is far larger and a governor's party is a looser signal
                // than a district's rep), or a faint neutral grey where no
                // governor is on record. No per-state bitmap clipping: see the
                // "- [ ]" note in "TO DO.md".
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                if let party {
                    r.fillColor = Self.partyUIColor(party, dark: parent.colorSchemeIsDark).withAlphaComponent(0.22)
                } else {
                    r.fillColor = UIColor.systemGray.withAlphaComponent(0.1)
                }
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
            governorAnnotationList.removeAll()
            governorsVisible = false

            // The user's own House delegation, pinned at the district's middle.
            for rep in parent.allRepresentatives {
                guard let boundary = parent.districtBoundaries.first(where: {
                    DistrictMapView.districtKey(state: $0.state, district: $0.district)
                        == DistrictMapView.districtKey(state: rep.state, district: rep.district)
                }) else { continue }
                mapView.addAnnotation(RepresentativeAnnotation(representative: rep, coordinate: boundary.centroid))
            }

            // One governor pin per state, at the state's centroid: built here
            // but only added once the camera is zoomed out past
            // `stateZoomThreshold` (see `updateGovernorVisibility`), where the
            // districts are slivers and the state is the legible, tappable layer.
            for boundary in parent.stateBoundaries {
                guard let governor = GovernorDirectory.governor(forState: boundary.state) else { continue }
                governorAnnotationList.append(GovernorAnnotation(governor: governor, coordinate: boundary.centroid))
            }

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

        /// Adds or removes the governor pins as the camera crosses
        /// `stateZoomThreshold`, so they only appear once the districts are too
        /// small to aim at and the state is the tappable layer — and hides them
        /// again past `worldOutlineZoomThreshold`, where the country-leader pins
        /// take over. Mirrors `updateWorldOverlayVisibility`; there are only ~50
        /// pins so they attach in one pass rather than in chunks.
        func updateGovernorVisibility(on mapView: MKMapView) {
            guard !governorAnnotationList.isEmpty else { return }
            let span = mapView.region.span.latitudeDelta
            let worldShowing = parent.showWorldMap && span > DistrictMapView.worldOutlineZoomThreshold
            let shouldShow = span > DistrictMapView.stateZoomThreshold && !worldShowing
            guard shouldShow != governorsVisible else { return }
            governorsVisible = shouldShow
            if shouldShow {
                mapView.addAnnotations(governorAnnotationList)
            } else {
                mapView.removeAnnotations(governorAnnotationList)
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

            if let governorAnnotation = annotation as? GovernorAnnotation {
                return portraitView(for: annotation, on: mapView) {
                    $0.configure(with: governorAnnotation.governor)
                }
            }

            guard let rep = annotation as? RepresentativeAnnotation else { return nil }
            return portraitView(for: annotation, on: mapView) {
                $0.configure(with: rep.representative)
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

        // MARK: - Camera

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            updateCenteredState(for: mapView.region)
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            updateAnnotationVisibility(on: mapView)
            updateWorldOverlayVisibility(on: mapView)
            updateGovernorVisibility(on: mapView)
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

            // Zoomed out far enough that individual districts are slivers: a
            // tap selects the whole state instead, opening `StateDetailSheet`.
            // Same bounding-box-then-raycast fast path as the district hit-test.
            if mapView.region.span.latitudeDelta > DistrictMapView.stateZoomThreshold {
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
    }
}

#endif
