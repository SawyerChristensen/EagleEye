//
//  StateFlagZoomLayer.swift
//  EagleEye
//
//  DESIGN OUTLINE ONLY — this feature is not implemented and nothing here is
//  wired into the map. It sketches the future "state flags when zoomed out"
//  layer so the intent survives in the codebase; the current map keeps its
//  flat party-color state outlines until this is built.
//
//  ─────────────────────────────────────────────────────────────────────────
//  Feature: fill each state's outline with that state's flag once the camera
//  is zoomed out far enough that individual districts are no longer legible,
//  mirroring how the world map already swaps in country-flag pattern fills at
//  `DistrictMapView.worldOutlineZoomThreshold` (see `CountryFlagDirectory` +
//  the `.countryOutline` overlay role in `DistrictMapRepresentable`).
//
//  Trigger / zoom handling:
//    • A `stateFlagZoomThreshold: CLLocationDegrees` on `DistrictMapView`
//      (somewhere between the district level and `worldOutlineZoomThreshold`),
//      evaluated against `mapView.region.span.latitudeDelta` on region change.
//    • Show/hide alongside the existing crossfade so the flags fade in as the
//      district tint fades out — reuse the coordinator's overlay-swap pattern
//      rather than rebuilding geometry per region change.
//
//  Rendering approach (to be decided when implemented):
//    • Preferred: the already-sketched `MapFlagOverlay` types (`ClippedFlag` /
//      `FlagOverlay` / `FlagOverlayRenderer`) — a per-state bitmap pre-clipped
//      to the state's outline, projected by MapKit exactly like the district
//      polygons so it stays glued to the map with no wobble.
//    • Simpler alternative: `UIColor(patternImage:)` on each state's
//      `MKPolygonRenderer`, exactly as the country layer does. Cheaper but the
//      flag tiles rather than fitting the outline once.
//    • Flag imagery comes from `StateFlagDirectory` (52 bundled PNGs) via
//      `StateFlagImage` / the `ImageCache`; no network in the common case.
//
//  This SwiftUI-side file is the home for any overlay/legend/attribution chrome
//  the feature needs (e.g. a small "flags" legend swatch). The MapKit overlay
//  plumbing belongs in `MapFlagOverlay.swift`; the show/hide + threshold logic
//  belongs alongside `updateWorldOverlayVisibility` in
//  `DistrictMapRepresentable.swift`; boundary geometry already comes from
//  `MapDataStore.stateBoundaries`.
//
//  See also: `Services/Map/StateFlagZoomController.swift` for the non-UI
//  coordination sketch.
//

import SwiftUI
import MapKit

// Intentionally empty — design outline only. Do not add implementation here
// without also updating "TO DO.md"'s map section.
