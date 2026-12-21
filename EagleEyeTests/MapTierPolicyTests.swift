//
//  MapTierPolicyTests.swift
//  EagleEyeTests
//
//  Pins the map's district ↔ state tier switching: the state tier must never
//  begin inside the user's own district framing, must always be reachable by
//  zooming out, and a camera hovering on the threshold must not flap between
//  tiers.
//

import Testing
@testable import Politica

struct MapTierPolicyTests {

    // MARK: Threshold

    @Test func thresholdIsTheBaselineWithoutADistrict() {
        #expect(MapTierPolicy.stateTierThreshold(districtFrameSpan: nil) == MapTierPolicy.baselineStateTierSpan)
    }

    @Test func thresholdIsTheBaselineForASmallDistrict() {
        // A city district frames at well under a degree; the fixed span wins.
        #expect(MapTierPolicy.stateTierThreshold(districtFrameSpan: 0.7) == MapTierPolicy.baselineStateTierSpan)
    }

    @Test func thresholdRisesAboveALargeDistrictsFraming() {
        // A large rural district framing at 11° doubles past the baseline
        // (22°, under the cap); opening the map on it must still be the
        // district tier.
        let threshold = MapTierPolicy.stateTierThreshold(districtFrameSpan: 11)
        #expect(threshold > MapTierPolicy.baselineStateTierSpan)
        #expect(threshold == 11 * MapTierPolicy.districtFrameMultiplier)
        #expect(MapTierPolicy.tier(forLatitudeSpan: 11, threshold: threshold, current: .district) == .district)
    }

    @Test func thresholdIsCappedSoGovernorsStayReachable() {
        // Alaska frames at 21.5° on an iPhone 18 Pro. Doubled, that was 43°:
        // past the furthest zoom-out over Alaska (27.6°, measured), so its
        // governor never appeared.
        let threshold = MapTierPolicy.stateTierThreshold(districtFrameSpan: 21.5)
        #expect(threshold == MapTierPolicy.maximumStateTierSpan)
        #expect(threshold < 27.6)
        // Still wider than Alaska's own framing: the map opens on the district tier.
        #expect(MapTierPolicy.tier(forLatitudeSpan: 21.5, threshold: threshold, current: .district) == .district)
    }

    @Test func baselineIsReachableAcrossTheLowerFortyEight() {
        // The furthest zoom-out shows less latitude the further north the
        // camera is: 37° at the northern border (49°N) on an iPhone 18 Pro.
        #expect(MapTierPolicy.baselineStateTierSpan < 37)
    }

    @Test func capSitsAboveTheBaseline() {
        #expect(MapTierPolicy.maximumStateTierSpan > MapTierPolicy.baselineStateTierSpan)
        #expect(MapTierPolicy.stateTierThreshold(districtFrameSpan: 1_000) == MapTierPolicy.maximumStateTierSpan)
    }

    @Test func thresholdIgnoresNonsenseSpans() {
        #expect(MapTierPolicy.stateTierThreshold(districtFrameSpan: 0) == MapTierPolicy.baselineStateTierSpan)
        #expect(MapTierPolicy.stateTierThreshold(districtFrameSpan: -3) == MapTierPolicy.baselineStateTierSpan)
        #expect(MapTierPolicy.stateTierThreshold(districtFrameSpan: .nan) == MapTierPolicy.baselineStateTierSpan)
        #expect(MapTierPolicy.stateTierThreshold(districtFrameSpan: .infinity) == MapTierPolicy.baselineStateTierSpan)
    }

    // MARK: Hysteresis

    @Test func entersTheStateTierOnlyStrictlyAboveTheThreshold() {
        #expect(MapTierPolicy.tier(forLatitudeSpan: 6, threshold: 6, current: .district) == .district)
        #expect(MapTierPolicy.tier(forLatitudeSpan: 6.01, threshold: 6, current: .district) == .state)
    }

    @Test func staysInTheStateTierJustBelowTheThreshold() {
        // Zooming back in to 5.9° after crossing at 6° must not bounce straight
        // back: the exit point is lower than the entry point.
        #expect(MapTierPolicy.tier(forLatitudeSpan: 5.9, threshold: 6, current: .state) == .state)
    }

    @Test func returnsToTheDistrictTierBelowTheHysteresisBand() {
        let exit = 6 * MapTierPolicy.hysteresis
        #expect(MapTierPolicy.tier(forLatitudeSpan: exit - 0.01, threshold: 6, current: .state) == .district)
        #expect(MapTierPolicy.tier(forLatitudeSpan: exit, threshold: 6, current: .state) == .state)
    }

    @Test func aPinchHoveringOnTheLineDoesNotFlap() {
        // Simulate a camera that jitters around the threshold frame to frame.
        var tier = MapTier.district
        var flips = 0
        for span in [5.8, 6.1, 5.95, 6.05, 5.9, 6.2, 5.85, 6.0] {
            let next = MapTierPolicy.tier(forLatitudeSpan: span, threshold: 6, current: tier)
            if next != tier { flips += 1 }
            tier = next
        }
        // One genuine crossing (5.8 → 6.1), then nothing: every later value
        // sits inside the hysteresis band.
        #expect(flips == 1)
        #expect(tier == .state)
    }
}
