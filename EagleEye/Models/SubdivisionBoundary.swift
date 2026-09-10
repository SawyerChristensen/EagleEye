//
//  SubdivisionBoundary.swift
//  EagleEye
//
//  The shared shape of every bundled world-map electoral subdivision — a UK
//  Westminster constituency, a Canadian federal riding, a Dáil constituency,
//  an Australian Commonwealth electorate, a German Bundestagswahlkreis. All
//  five are bundled from a national boundary dataset into the same compact
//  `{id, name, rings}` JSON, decoded into structs with an identical set of
//  members, drawn on the world-zoom map as the same thin unfilled stroke, and
//  hit-tested the same way. This protocol lets `MapDataStore` /
//  `DistrictMapRepresentable` / `DistrictMapView` drive them off one
//  abstraction instead of five parallel copies of every overlay-build,
//  renderer, hit-test, and detail-sheet block — mirroring the
//  `LegislatureListStore` / `LegislatureMembersView` collapse already done for
//  the list UI (see `docs/InternationalLegislatureSharedComponents.md`).
//

import Foundation
import CoreLocation
import MapKit

/// A single electoral subdivision's border geometry, as bundled for the
/// Politica+ world map. Every conforming struct
/// (`UKConstituencyBoundary` / `CanadaRidingBoundary` /
/// `IrelandConstituencyBoundary` / `AustraliaElectorateBoundary` /
/// `GermanyWahlkreisBoundary`) already carries exactly these members.
protocol SubdivisionBoundary: Identifiable where ID == String {
    /// The national boundary dataset's own code for this subdivision
    /// (ONS `PCON24CD`, Elections Canada `FEDNUM`, etc.).
    var id: String { get }
    /// The subdivision's display name.
    var name: String { get }
    /// Full-detail border geometry (simplified to ~110m at load).
    var rings: [[CLLocationCoordinate2D]] { get }
    /// A coarser copy (simplified to ~2km) for drawing once zoomed out.
    var coarseRings: [[CLLocationCoordinate2D]] { get }
    /// One full-detail `MKPolygon` per ring, ready to hand to MapKit.
    var fillPolygons: [MKPolygon] { get }
    /// This boundary's bounding box in Mercator map-point space, for the
    /// fast reject in a tap hit-test.
    var boundingBox: MKMapRect { get }
    /// A point near the geometric middle, used to pin the member annotation.
    var centroid: CLLocationCoordinate2D { get }
    /// Whether `point` falls inside any of this boundary's rings (ray-casting).
    func contains(_ point: CLLocationCoordinate2D) -> Bool
}

/// Identifies one bundled world-map subdivision layer. Adding a country means
/// adding a case here and one entry in `MapDataStore.subdivisionLoaders` — the
/// overlay build, renderer, hit-test, and detail-sheet plumbing are all driven
/// off `SubdivisionBoundary` rather than per-country copies.
enum SubdivisionLayerKind: CaseIterable {
    case ukConstituency
    case canadaRiding
    case irelandConstituency
    case australiaElectorate
    case germanyWahlkreis
    /// Brazil has no single-member districts — deputados are elected statewide
    /// by open-list PR — so this layer's boundaries are the 27 federal units
    /// (`BrazilStateBoundary`), and a tap surfaces the whole deputado
    /// delegation rather than one sitting member.
    case brazilState
    /// The Netherlands has no geographic districts either — all 150 Tweede
    /// Kamer seats are elected in a single nationwide constituency by open-list
    /// PR — so this layer's boundaries are the 12 provincies
    /// (`NetherlandsProvinceBoundary`), drawn purely as a context overlay, and
    /// a tap surfaces a note that members are elected nationwide rather than
    /// any sitting member.
    case netherlandsProvince
    /// Sweden has no single-member districts — the Riksdag's 349 seats are
    /// filled by party-list PR across 29 multi-member constituencies grouped on
    /// the 21 counties (län) — so this layer's boundaries are the counties
    /// (`SwedenConstituencyBoundary`), drawn purely as a context overlay, and a
    /// tap surfaces a note that members are elected by multi-member PR rather
    /// than any sitting member.
    case swedenConstituency
    /// Norway has no single-member districts either — the Storting's 169 seats
    /// are filled by party-list PR across 19 multi-member electoral districts
    /// (valgdistrikter) coinciding with the pre-2020 counties (fylker) — so this
    /// layer's boundaries are those districts (`NorwayCountyBoundary`), drawn
    /// purely as a context overlay, and a tap surfaces a note that members are
    /// elected by multi-member PR rather than any sitting member.
    case norwayCounty
    /// France elects its 577 Assemblée nationale députés from single-member
    /// circonscriptions législatives by two-round majority vote — like the UK
    /// / Canada / Ireland / Australia / Germany, not the PR-list countries
    /// above — so this layer's boundaries (`FranceConstituencyBoundary`) are
    /// real single-member districts and a tap resolves the sitting député.
    case franceConstituency
}
