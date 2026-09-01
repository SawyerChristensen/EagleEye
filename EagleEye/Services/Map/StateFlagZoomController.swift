//
//  StateFlagZoomController.swift
//  EagleEye
//
//  DESIGN OUTLINE ONLY — this feature is not implemented and nothing here is
//  wired into the map. It sketches the non-UI coordination for the future
//  "state flags when zoomed out" layer; see
//  `Views/Map/StateFlagZoomLayer.swift` for the SwiftUI-side sketch.
//
//  ─────────────────────────────────────────────────────────────────────────
//  Responsibility: decide *when* the state-flag fills should be visible and
//  hand the map coordinator a ready-to-draw set of per-state flag overlays,
//  keeping that logic out of `DistrictMapRepresentable.Coordinator` (which is
//  already large) and out of the SwiftUI view.
//
//  Proposed shape:
//    • `func shouldShowStateFlags(for span: MKCoordinateSpan) -> Bool`
//        span.latitudeDelta > DistrictMapView.stateFlagZoomThreshold,
//        and below `worldOutlineZoomThreshold` so state flags and country
//        flags never fight for the same screen. Pure, unit-testable.
//    • `func clippedFlags(for boundaries: [MapBoundary]) async -> [ClippedFlag]`
//        one entry per state: rasterize `StateFlagDirectory` imagery, clip to
//        the state's outline path in map space (see `MapFlagOverlay`'s
//        commented `Coordinator.clippedFlag` note), cache by state code so a
//        color-scheme/region churn doesn't re-clip. Feeds `FlagOverlay`s that
//        the coordinator adds/removes in its overlay-swap step.
//    • Optional prefetch: warm the flag bitmap cache via `ImageCache` when the
//      camera first passes the district level, so the fade-in isn't janky.
//
//  Inputs: `MapDataStore.stateBoundaries`, `StateFlagDirectory`, the current
//  `MKCoordinateRegion`. Outputs: an ordered `[ClippedFlag]` / `[FlagOverlay]`
//  plus a visibility bool. No persistent state beyond the bitmap cache.
//

import Foundation
import MapKit

// Intentionally empty — design outline only. Do not add implementation here
// without also updating "TO DO.md"'s map section.
