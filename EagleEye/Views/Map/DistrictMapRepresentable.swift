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
    /// Westminster constituency outlines, drawn on top of the country outlines
    /// at the same zoom threshold and behind the same Politica+ gate — see
    /// `UKConstituencyBoundaryLoader`.
    let ukConstituencyBoundaries: [UKConstituencyBoundary]
    /// Canadian federal electoral district ("riding") outlines, drawn on top of
    /// the country outlines at the same zoom threshold and behind the same
    /// Politica+ gate — see `CanadaRidingBoundaryLoader`.
    let canadaRidingBoundaries: [CanadaRidingBoundary]
    /// Dáil Éireann constituency outlines, drawn on top of the country outlines
    /// at the same zoom threshold and behind the same Politica+ gate — see
    /// `IrelandConstituencyBoundaryLoader`.
    let irelandConstituencyBoundaries: [IrelandConstituencyBoundary]
    /// Commonwealth electoral division ("electorate") outlines, drawn on top of
    /// the country outlines at the same zoom threshold and behind the same
    /// Politica+ gate — see `AustraliaElectorateBoundaryLoader`.
    let australiaElectorateBoundaries: [AustraliaElectorateBoundary]
    /// Bundestagswahlkreis outlines, drawn on top of the country outlines at the
    /// same zoom threshold and behind the same Politica+ gate — see
    /// `GermanyWahlkreisBoundaryLoader`.
    let germanyWahlkreisBoundaries: [GermanyWahlkreisBoundary]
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
    @Binding var selectedUKConstituency: UKConstituencyBoundary?
    @Binding var selectedCanadaRiding: CanadaRidingBoundary?
    @Binding var selectedIrelandConstituency: IrelandConstituencyBoundary?
    @Binding var selectedAustraliaElectorate: AustraliaElectorateBoundary?
    @Binding var selectedGermanyWahlkreis: GermanyWahlkreisBoundary?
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
        let overlaySignature = "\(districtBoundaries.count)-\(stateBoundaries.count)-\(countryBoundaries.count)-\(disputedBorders.count)-\(ukConstituencyBoundaries.count)-\(canadaRidingBoundaries.count)-\(irelandConstituencyBoundaries.count)-\(australiaElectorateBoundaries.count)-\(germanyWahlkreisBoundaries.count)-\(partyByDistrict.count)-\(colorSchemeIsDark)-\(showWorldMap)"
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
            case ukConstituencyOutline
            case canadaRidingOutline
            case irelandConstituencyOutline
            case australiaElectorateOutline
            case germanyWahlkreisOutline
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
        /// UK constituency outlines, toggled with the country outlines at
        /// `worldOutlineZoomThreshold`. Added after the country outlines so they
        /// draw on top of them.
        private var ukConstituencyOverlayList: [MKMultiPolygon] = []
        /// Canadian riding outlines, toggled with the country outlines at
        /// `worldOutlineZoomThreshold`. Added after the country outlines so they
        /// draw on top of them.
        private var canadaRidingOverlayList: [MKMultiPolygon] = []
        /// Dáil constituency outlines, toggled with the country outlines at
        /// `worldOutlineZoomThreshold`. Added after the country outlines so they
        /// draw on top of them.
        private var irelandConstituencyOverlayList: [MKMultiPolygon] = []
        /// Commonwealth electoral division outlines, toggled with the country
        /// outlines at `worldOutlineZoomThreshold`. Added after the country
        /// outlines so they draw on top of them.
        private var australiaElectorateOverlayList: [MKMultiPolygon] = []
        /// Bundestagswahlkreis outlines, toggled with the country outlines at
        /// `worldOutlineZoomThreshold`. Added after the country outlines so they
        /// draw on top of them.
        private var germanyWahlkreisOverlayList: [MKMultiPolygon] = []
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
            ukConstituencyOverlayList.removeAll()
            canadaRidingOverlayList.removeAll()
            irelandConstituencyOverlayList.removeAll()
            australiaElectorateOverlayList.removeAll()
            germanyWahlkreisOverlayList.removeAll()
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

            // State outlines, one overlay per state.
            var stateOverlays: [MKMultiPolygon] = []
            for boundary in parent.stateBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .stateOutline
                stateOverlays.append(overlay)
            }
            mapView.addOverlays(stateOverlays, level: .aboveLabels)

            // World country outlines, disputed border lines, and UK constituency
            // outlines: built here but not added to the map yet —
            // `updateWorldOverlayVisibility` adds them once the camera is zoomed
            // out past `worldOutlineZoomThreshold`, and only when the Politica+
            // world map is unlocked.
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
            for boundary in parent.ukConstituencyBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .ukConstituencyOutline
                ukConstituencyOverlayList.append(overlay)
            }
            for boundary in parent.canadaRidingBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .canadaRidingOutline
                canadaRidingOverlayList.append(overlay)
            }
            for boundary in parent.irelandConstituencyBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .irelandConstituencyOutline
                irelandConstituencyOverlayList.append(overlay)
            }
            for boundary in parent.australiaElectorateBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .australiaElectorateOutline
                australiaElectorateOverlayList.append(overlay)
            }
            for boundary in parent.germanyWahlkreisBoundaries {
                guard !boundary.fillPolygons.isEmpty else { continue }
                let overlay = MKMultiPolygon(boundary.fillPolygons)
                overlayRoles[ObjectIdentifier(overlay)] = .germanyWahlkreisOutline
                germanyWahlkreisOverlayList.append(overlay)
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
                countryOverlayList.count + ukConstituencyOverlayList.count
                    + canadaRidingOverlayList.count + irelandConstituencyOverlayList.count
                    + australiaElectorateOverlayList.count + germanyWahlkreisOverlayList.count
                    + disputedBorderOverlayList.count
            )
            pending.append(contentsOf: countryOverlayList as [MKOverlay])
            pending.append(contentsOf: ukConstituencyOverlayList as [MKOverlay])
            pending.append(contentsOf: canadaRidingOverlayList as [MKOverlay])
            pending.append(contentsOf: irelandConstituencyOverlayList as [MKOverlay])
            pending.append(contentsOf: australiaElectorateOverlayList as [MKOverlay])
            pending.append(contentsOf: germanyWahlkreisOverlayList as [MKOverlay])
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
            case .ukConstituencyOutline:
                // A thin unfilled stroke layered over the UK's country outline,
                // subdividing it into its 650 Westminster constituencies.
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.45)
                r.lineWidth = 0.75
                r.alpha = 1.0
                renderer = r
            case .canadaRidingOutline:
                // The same thin unfilled stroke as the UK constituencies,
                // subdividing Canada into its 343 federal electoral districts.
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.45)
                r.lineWidth = 0.75
                r.alpha = 1.0
                renderer = r
            case .irelandConstituencyOutline:
                // The same thin unfilled stroke as the UK/Canada subdivisions,
                // splitting Ireland into its 43 Dáil constituencies.
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.45)
                r.lineWidth = 0.75
                r.alpha = 1.0
                renderer = r
            case .australiaElectorateOutline:
                // The same thin unfilled stroke as the UK/Canada/Ireland
                // subdivisions, splitting Australia into its 150 Commonwealth
                // electoral divisions.
                let r = MKMultiPolygonRenderer(multiPolygon: overlay as! MKMultiPolygon)
                r.fillColor = nil
                r.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.45)
                r.lineWidth = 0.75
                r.alpha = 1.0
                renderer = r
            case .germanyWahlkreisOutline:
                // The same thin unfilled stroke as the UK/Canada/Ireland/
                // Australia subdivisions, splitting Germany into its 299
                // Bundestagswahlkreise.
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
                // A UK constituency is far smaller than the UK's country
                // outline, so a hit there is the more specific answer — test
                // those first and only fall through to the country outlines.
                if let constituency = parent.ukConstituencyBoundaries.first(where: { boundary in
                    boundary.boundingBox.contains(tapMapPoint) && boundary.contains(coordinate)
                }) {
                    parent.selectedUKConstituency = constituency
                    return
                }
                // Same reasoning for a Canadian riding: far smaller than the
                // country outline, so a hit there is the more specific answer.
                if let riding = parent.canadaRidingBoundaries.first(where: { boundary in
                    boundary.boundingBox.contains(tapMapPoint) && boundary.contains(coordinate)
                }) {
                    parent.selectedCanadaRiding = riding
                    return
                }
                // Same reasoning for a Dáil constituency: far smaller than the
                // country outline, so a hit there is the more specific answer.
                if let constituency = parent.irelandConstituencyBoundaries.first(where: { boundary in
                    boundary.boundingBox.contains(tapMapPoint) && boundary.contains(coordinate)
                }) {
                    parent.selectedIrelandConstituency = constituency
                    return
                }
                // Same reasoning for a Commonwealth electoral division: far
                // smaller than the country outline, so a hit there is the more
                // specific answer.
                if let electorate = parent.australiaElectorateBoundaries.first(where: { boundary in
                    boundary.boundingBox.contains(tapMapPoint) && boundary.contains(coordinate)
                }) {
                    parent.selectedAustraliaElectorate = electorate
                    return
                }
                // Same reasoning for a Bundestagswahlkreis: far smaller than the
                // country outline, so a hit there is the more specific answer.
                if let wahlkreis = parent.germanyWahlkreisBoundaries.first(where: { boundary in
                    boundary.boundingBox.contains(tapMapPoint) && boundary.contains(coordinate)
                }) {
                    parent.selectedGermanyWahlkreis = wahlkreis
                    return
                }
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

#endif
