//
//  MapFramingTests.swift
//  EagleEyeTests
//
//  Pins `MapFraming.region(enclosing:)`, which frames the user's own district
//  for the map's opening view and recenter button. Alaska's district crosses
//  the ±180° meridian, and the old min/max framing made a region 468° wide
//  centered near Greenwich: MapKit throws on a region that wide, so the app
//  crashed for Alaska users as soon as the map framed their district.
//

import Testing
import CoreLocation
import MapKit
@testable import Politica

struct MapFramingTests {

    private static func coordinate(_ latitude: Double, _ longitude: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    // MARK: Ordinary geometry

    @Test func noPointsHaveNoRegion() {
        #expect(MapFraming.region(enclosing: []) == nil)
    }

    @Test func framesAnOrdinaryDistrictAroundItsPaddedExtent() throws {
        let region = try #require(MapFraming.region(enclosing: [
            Self.coordinate(40, -112), Self.coordinate(42, -110), Self.coordinate(41, -111),
        ]))
        #expect(region.center.latitude == 41)
        #expect(region.center.longitude == -111)
        #expect(abs(region.span.latitudeDelta - 2.6) < 1e-9)
        #expect(abs(region.span.longitudeDelta - 2.6) < 1e-9)
    }

    @Test func neverFramesNarrowerThanTheMinimumSpan() throws {
        let region = try #require(MapFraming.region(enclosing: [Self.coordinate(38.9, -77.0)]))
        #expect(region.span.latitudeDelta == 0.3)
        #expect(region.span.longitudeDelta == 0.3)
    }

    // MARK: The ±180° meridian

    @Test func framesAcrossTheAntimeridianInsteadOfAroundTheGlobe() throws {
        // Attu Island (+172.9°), the Aleutians either side of 180°, the North
        // Slope and the panhandle (−130°): about 57° wide across the meridian.
        let region = try #require(MapFraming.region(enclosing: [
            Self.coordinate(52.9, 172.9), Self.coordinate(51.4, 179.5), Self.coordinate(51.2, -179.1),
            Self.coordinate(71.4, -156.8), Self.coordinate(55.0, -130.0),
        ]))
        #expect(abs(region.center.longitude - -158.55) < 1e-9)
        #expect(abs(region.span.longitudeDelta - 57.1 * 1.3) < 1e-9)
        #expect(abs(region.center.latitude - 61.3) < 1e-9)
    }

    @Test func framesAlaskasRealDistrictOnAlaska() throws {
        let alaska = try #require(
            BoundaryLoader.loadDistricts(congress: CongressionalDistrictMap.newestCongress)
                .first { $0.state == "AK" }
        )
        let region = try #require(MapFraming.region(enclosing: alaska.rings.flatMap { $0 }))
        // Centered over the Alaska Peninsula, not the Atlantic.
        #expect((-165.0 ... -150.0).contains(region.center.longitude))
        #expect((58.0 ... 64.0).contains(region.center.latitude))
        #expect(region.span.longitudeDelta < 90)
    }

    /// Every district the app can draw must frame to a region MapKit accepts,
    /// or `setRegion` throws and the app crashes when the map frames it.
    @Test(arguments: [CongressionalDistrictMap.newestCongress] + CongressionalDistrictMap.olderCongresses.sorted())
    func everyBundledDistrictFramesToARegionMapKitAccepts(congress: Int) throws {
        let districts = BoundaryLoader.loadDistricts(congress: congress)
        #expect(!districts.isEmpty)
        for district in districts {
            let region = try #require(MapFraming.region(enclosing: district.rings.flatMap { $0 }))
            let label = "\(district.state)-\(district.district ?? 0)"
            #expect(CLLocationCoordinate2DIsValid(region.center), "\(label) center \(region.center)")
            #expect((0 ... 180).contains(region.span.latitudeDelta), "\(label) lat span \(region.span.latitudeDelta)")
            #expect((0 ... 360).contains(region.span.longitudeDelta), "\(label) lon span \(region.span.longitudeDelta)")
            // No House district is anywhere near half the globe wide; a span
            // past 180° means the meridian wasn't handled.
            #expect(region.span.longitudeDelta < 180, "\(label) lon span \(region.span.longitudeDelta)")
        }
    }
}
