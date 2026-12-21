//
//  CongressionalDistrictBoundaryLoaderTests.swift
//  EagleEyeTests
//

import Testing
import Foundation
import CoreLocation
@testable import Politica

/// Coverage for the bundled House maps (`Resources/CongressionalDistricts.json`,
/// the newest Congress in full, and `CongressionalDistricts<N>.json`, an older
/// Congress's lines for the states that redrew) and
/// `BoundaryLoader.loadDistricts(congress:)`, which lays one over the other.
/// Every map the app can draw must decode, reconcile to the 435 voting seats
/// (with at-large states carrying a single `district == 0` feature) plus the DC
/// and Puerto Rico delegate seats, have no empty ring, resolve every district
/// to a real state, and put known places in the districts the Census Bureau
/// puts them in on that Congress's map.
struct CongressionalDistrictBoundaryLoaderTests {

    /// The six single-seat states, each drawn as one at-large (`district == 0`)
    /// feature rather than a numbered district.
    private static let atLargeStates: Set<String> = ["AK", "DE", "ND", "SD", "VT", "WY"]

    /// Every map the app can draw: the newest, and each older one.
    static let congresses = [CongressionalDistrictMap.newestCongress] + CongressionalDistrictMap.olderCongresses.sorted()

    /// Parsed once per map; each parse simplifies ~200k vertices.
    private static let maps: [Int: [MapBoundary]] = Dictionary(
        uniqueKeysWithValues: congresses.map { ($0, BoundaryLoader.loadDistricts(congress: $0)) }
    )

    private func districts(_ congress: Int) -> [MapBoundary] {
        Self.maps[congress] ?? []
    }

    @Test(arguments: congresses)
    func loadsBundledDistrictBoundaries(congress: Int) {
        // 429 numbered seats + 6 at-large states + DC + PR = 437.
        #expect(districts(congress).count == 437)
    }

    @Test(arguments: congresses)
    func everyDistrictCarriesTheCongressOfItsMap(congress: Int) {
        #expect(districts(congress).allSatisfy { $0.congress == congress })
    }

    @Test(arguments: congresses)
    func seatCountReconcilesToTheHouse(congress: Int) {
        let districts = districts(congress)
        let numbered = districts.filter { ($0.district ?? 0) > 0 }
        let atLarge = districts.filter { $0.district == 0 }
        #expect(numbered.count == 429)
        // Six single-seat states + DC + PR are each an at-large feature.
        #expect(atLarge.count == 8)
        #expect(Set(atLarge.map(\.state)) == Self.atLargeStates.union(["DC", "PR"]))
        // 429 numbered + the 6 at-large *states* = the 435 voting seats.
        #expect(numbered.count + Self.atLargeStates.count == 435)
    }

    @Test(arguments: congresses)
    func everyDistrictHasNonEmptyGeometry(congress: Int) {
        for district in districts(congress) {
            let hasEmptyRing = district.rings.contains { $0.isEmpty }
            #expect(!district.rings.isEmpty, "\(district.id) has no rings")
            #expect(!hasEmptyRing, "\(district.id) has an empty ring")
            #expect(!district.fillPolygons.isEmpty, "\(district.id) has no drawable polygons")
            #expect(district.fillPolygons.count <= district.rings.count)
        }
    }

    @Test(arguments: congresses)
    func everyDistrictResolvesToARealState(congress: Int) {
        let stateCodes = Set(BoundaryLoader.loadStates().map(\.state))
        #expect(stateCodes.count == 52)
        for district in districts(congress) {
            let known = stateCodes.contains(district.state)
            #expect(known, "\(district.id) has unknown state \(district.state)")
        }
    }

    /// `id` is the two-digit state FIPS code followed by the two-digit district
    /// number (`"0602"` = California's 2nd), so its prefix must match the state
    /// feature's FIPS `id`.
    @Test(arguments: congresses)
    func districtIDsAreFourDigitsUniqueAndFIPSPrefixed(congress: Int) {
        let stateFIPS = Dictionary(
            uniqueKeysWithValues: BoundaryLoader.loadStates().map { ($0.state, $0.id) }
        )
        let districts = districts(congress)
        let ids = districts.map(\.id)
        #expect(Set(ids).count == ids.count)
        for district in districts {
            let allDigits = district.id.allSatisfy(\.isNumber)
            let prefixMatchesState = String(district.id.prefix(2)) == stateFIPS[district.state]
            #expect(district.id.count == 4, "district id \(district.id) is not four digits")
            #expect(allDigits, "district id \(district.id) is not numeric")
            #expect(prefixMatchesState,
                    "\(district.id) prefix does not match \(district.state)'s FIPS code")
        }
    }

    @Test(arguments: congresses)
    func atLargeStatesHaveExactlyOneAtLargeFeature(congress: Int) {
        let districts = districts(congress)
        for code in Self.atLargeStates {
            let forState = districts.filter { $0.state == code }
            #expect(forState.count == 1, "\(code) should be a single at-large seat")
            #expect(forState.first?.district == 0, "\(code)'s only seat should be at-large")
        }
    }

    @Test(arguments: congresses)
    func noDuplicateStateDistrictPairs(congress: Int) {
        let pairs = districts(congress).map { "\($0.state)-\($0.district ?? 0)" }
        #expect(Set(pairs).count == pairs.count)
    }

    @Test func knownDistrictIsPresentWithPlausibleCentroid() {
        let californiaSecond = districts(CongressionalDistrictMap.newestCongress).first { $0.id == "0602" }
        #expect(californiaSecond != nil)
        #expect(californiaSecond?.state == "CA")
        #expect(californiaSecond?.district == 2)
        let centroid = californiaSecond?.centroid
        #expect(centroid.map { (32.0 ... 42.5).contains($0.latitude) } == true)
        #expect(centroid.map { (-125.0 ... -114.0).contains($0.longitude) } == true)
    }

    // MARK: - Which lines each map has

    /// Each file says which Congress it draws, so a regenerated file can't be
    /// bundled under the wrong number without this failing.
    @Test(arguments: congresses)
    func bundledFileSaysWhichCongressItDraws(congress: Int) throws {
        let resource = CongressionalDistrictMap.resource(for: congress)
        let url = try #require(Bundle.main.url(forResource: resource, withExtension: "json"))
        struct Header: Decodable { let congress: Int }
        #expect(try JSONDecoder().decode(Header.self, from: Data(contentsOf: url)).congress == congress)
    }

    /// An older map patches exactly the states that redrew for the next
    /// Congress, each in full; everywhere else it shares the newest's lines.
    @Test(arguments: CongressionalDistrictMap.olderCongresses.sorted())
    func olderMapDiffersOnlyInTheStatesThatRedrew(congress: Int) throws {
        let redrawn = try #require(CongressionalDistrictMap.redrawnStates[congress + 1])
        let older = districts(congress)
        let newest = districts(CongressionalDistrictMap.newestCongress)
        let newestByID = Dictionary(uniqueKeysWithValues: newest.map { ($0.id, $0) })

        var changed: Set<String> = []
        for district in older {
            let counterpart = try #require(newestByID[district.id], "\(district.id) missing from the newest map")
            let same = district.rings.count == counterpart.rings.count && zip(district.rings, counterpart.rings).allSatisfy { a, b in
                a.count == b.count && zip(a, b).allSatisfy { $0.latitude == $1.latitude && $0.longitude == $1.longitude }
            }
            if !same { changed.insert(district.state) }
        }
        #expect(changed == redrawn)
    }

    /// The places the Map tab is checked against, in the districts the Census
    /// Bureau's TIGERweb layers put them in for each Congress (checked
    /// 2026-12-21): Austin and Ogden moved; Kansas City did not.
    @Test(arguments: [
        (30.27, -97.742, "TX", 37, 10),     // Austin
        (39.105, -94.570, "MO", 5, 5),      // Kansas City
        (41.22, -111.99, "UT", 1, 2),       // Ogden
    ])
    func knownPlacesFallInTheirDistricts(latitude: Double, longitude: Double, state: String, in119th: Int, in120th: Int) {
        let point = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        for (congress, expected) in [(119, in119th), (120, in120th)] {
            let hits = districts(congress).filter { $0.contains(point) }
            #expect(hits.map(\.state) == [state], "\(congress)th: \(hits.map(\.id))")
            #expect(hits.map(\.district) == [expected], "\(congress)th: \(hits.map(\.id))")
        }
    }

    /// Holes are bundled as rings of their own. A point in Tennessee's 2nd
    /// where it pokes into a hole in the 3rd is inside two of the 3rd's rings
    /// and so outside the 3rd.
    @Test func aPointInAHoleBelongsToTheDistrictInside() {
        let point = CLLocationCoordinate2D(latitude: 35.6152, longitude: -84.5314)
        let hits = districts(120).filter { $0.contains(point) }
        #expect(hits.map(\.id) == ["4702"])
    }
}
