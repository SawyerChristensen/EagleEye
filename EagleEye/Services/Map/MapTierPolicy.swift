//
//  MapTierPolicy.swift
//  EagleEye
//
//  Decides which of the map's two tiers the camera is in — the district tier
//  (party-colored district fills, representative pins, early-voting dots) or
//  the state tier (governor-party state tints, one governor pin per state) —
//  and keeps that decision from flapping mid-gesture. Pure and `Foundation`-
//  only so `MapTierPolicyTests` can pin the numbers without a map view.
//
//  The state tier was previously keyed to a single fixed latitude span, which
//  had two problems: a user whose district is large (think Montana or a rural
//  Texas seat) could open the map already past it, so their governor sat in
//  the middle of their district next to their representative; and the
//  threshold was crossed and re-crossed every frame of a pinch that hovered on
//  it, re-adding and re-removing pins on each one. `stateTierThreshold` fixes
//  the first by raising the threshold above the user's own district framing;
//  `tier(forLatitudeSpan:threshold:current:)` fixes the second with
//  hysteresis.
//

import Foundation

/// Which layer of the map the camera is currently showing.
enum MapTier: Equatable {
    /// Zoomed in: congressional districts are the legible, tappable unit.
    case district
    /// Zoomed out: districts are slivers; states are the legible unit.
    case state
}

enum MapTierPolicy {
    /// The latitude span (degrees) past which the camera is in the state tier
    /// regardless of district size. On a portrait phone 20° shows about 16° of
    /// longitude: Nevada through Colorado, Arizona up to Idaho, a dozen states
    /// at once. The owner asked twice in December 2026 for the governors to
    /// need more zooming out: 6° put them up while one state filled the
    /// screen, and 12° while Utah and half of each neighbor did. The furthest
    /// zoom-out reaches at least 37° anywhere in the lower 48 (at 49°N), so
    /// 20° is always reachable there.
    static let baselineStateTierSpan: Double = 20

    /// How much wider than the user's own district framing the camera must be
    /// before the state tier takes over. 2× means the user has zoomed out well
    /// past their own district (not a nudge) before the governor comes in.
    static let districtFrameMultiplier: Double = 2

    /// The highest the threshold may go, however large the district, so the
    /// governors can always be reached by zooming out. Measured on an iPhone
    /// 18 Pro (December 2026): the furthest zoom-out shows 27.6° of latitude
    /// over Alaska but 47.7° further south, because Mercator stretches the far
    /// north. Alaska, the largest district, frames at 21.5°; doubled, that was
    /// 43°, out of reach, so its governor never appeared. 24° sits between
    /// Alaska's framing and that limit with room on both sides. Not measured
    /// on iPad or other phone sizes.
    static let maximumStateTierSpan: Double = 24

    /// Once in the state tier, the camera must zoom back in past this fraction
    /// of the threshold before the district tier returns. The gap keeps a
    /// pinch that settles right on the line from flipping tiers every frame.
    static let hysteresis: Double = 0.85

    /// The latitude span above which the state tier begins.
    ///
    /// - Parameter districtFrameSpan: the latitude span the map actually shows
    ///   when framing the user's own district (after fitting that region to the
    ///   view's aspect ratio), or `nil` when the user's district isn't known.
    ///   The threshold is never below `baselineStateTierSpan`, never so low
    ///   that the user's own district framing already counts as "zoomed out",
    ///   and never above `maximumStateTierSpan`, so it can always be reached.
    ///   (A district framing wider than that cap would open on the state tier;
    ///   Alaska, at 21.5° on an iPhone 18 Pro, doesn't.)
    static func stateTierThreshold(districtFrameSpan: Double?) -> Double {
        guard let districtFrameSpan, districtFrameSpan.isFinite, districtFrameSpan > 0 else {
            return baselineStateTierSpan
        }
        return min(
            max(baselineStateTierSpan, districtFrameSpan * districtFrameMultiplier),
            maximumStateTierSpan
        )
    }

    /// The tier for a camera whose visible latitude span is `span`, given the
    /// tier it is currently in. Entering the state tier needs `span` strictly
    /// above `threshold`; leaving it needs `span` below `threshold × hysteresis`.
    static func tier(forLatitudeSpan span: Double, threshold: Double, current: MapTier) -> MapTier {
        switch current {
        case .district:
            return span > threshold ? .state : .district
        case .state:
            return span < threshold * hysteresis ? .district : .state
        }
    }
}
