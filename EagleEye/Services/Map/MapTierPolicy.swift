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
    /// regardless of district size — a span this tall shows several states at
    /// once on a phone, and districts have shrunk to slivers.
    static let baselineStateTierSpan: Double = 6

    /// How much wider than the user's own district framing the camera must be
    /// before the state tier takes over. 1.6× means a pinch out that visibly
    /// clears the district (not a nudge) is what brings the governor in.
    static let districtFrameMultiplier: Double = 1.6

    /// Once in the state tier, the camera must zoom back in past this fraction
    /// of the threshold before the district tier returns. The gap keeps a
    /// pinch that settles right on the line from flipping tiers every frame.
    static let hysteresis: Double = 0.85

    /// The latitude span above which the state tier begins.
    ///
    /// - Parameter districtFrameSpan: the latitude span the map actually shows
    ///   when framing the user's own district (after fitting that region to the
    ///   view's aspect ratio), or `nil` when the user's district isn't known.
    ///   The threshold is never below `baselineStateTierSpan`, and never so low
    ///   that the user's own district framing already counts as "zoomed out".
    static func stateTierThreshold(districtFrameSpan: Double?) -> Double {
        guard let districtFrameSpan, districtFrameSpan.isFinite, districtFrameSpan > 0 else {
            return baselineStateTierSpan
        }
        return max(baselineStateTierSpan, districtFrameSpan * districtFrameMultiplier)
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
