//
//  CongressionalDistrictMap.swift
//  EagleEye
//
//  Which Congress's House map the Map tab draws. A district number names a
//  place only together with its Congress: states redraw between Congresses,
//  so the map has to be the one the members on it were elected on.
//
//  The bundled maps, built by `tools/congressional_districts.py` from Census
//  Bureau boundary files:
//    CongressionalDistricts.json     the 120th Congress, every district
//    CongressionalDistricts119.json  the 119th, only the states that redrew
//                                    for the 120th
//

import Foundation

enum CongressionalDistrictMap {
    /// The newest map bundled, drawn in full from `CongressionalDistricts.json`.
    static let newestCongress = 120

    /// Older maps bundled as a patch over the next one: only the states whose
    /// lines changed, in `CongressionalDistricts<congress>.json`.
    static let olderCongresses: Set<Int> = [119]

    /// The states that redrew their House districts for a Congress, i.e. whose
    /// lines differ from the Congress before. The generator prints this list
    /// from the Census Bureau's TIGERweb layers for both Congresses, the same
    /// layers `CensusGeocoder` reads for the Your Reps tab, so the two agree.
    static let redrawnStates: [Int: Set<String>] = [
        120: ["AL", "CA", "FL", "LA", "NC", "OH", "TN", "TX", "UT"],
    ]

    /// The bundle resource holding `congress`'s map (or, for an older
    /// Congress, the states it patches).
    static func resource(for congress: Int) -> String {
        congress == newestCongress ? "CongressionalDistricts" : "CongressionalDistricts\(congress)"
    }

    /// The map to draw beside a House roster from `congress`: that Congress's
    /// own when it's bundled. A roster newer than the newest map (an app that
    /// hasn't been updated since) gets the newest, which still holds for every
    /// state that hasn't redrawn since.
    static func edition(forRosterOf congress: Int) -> Int {
        if congress >= newestCongress || olderCongresses.contains(congress) {
            return min(congress, newestCongress)
        }
        return olderCongresses.min() ?? newestCongress
    }

    // MARK: - Census figures

    /// The newest ACS 5-year edition and the Congress whose districts the
    /// Bureau tabulated it on. The 2024 edition is the first on the 119th's
    /// lines (2022 and 2023 used the 118th's). Move both when a newer edition
    /// on newer lines comes out.
    static let acsVintage = 2024
    static let acsCongress = 119

    /// The ACS 5-year edition whose congressional-district figures describe
    /// `state`'s districts as `congress`'s map draws them, or `nil` when no
    /// published edition does yet: a state that redrew after `acsCongress`
    /// would get another area's numbers under the same district number.
    static func acsVintage(state: String, congress: Int) -> Int? {
        guard congress >= acsCongress else { return nil }
        var later = congress
        while later > acsCongress {
            // A Congress this file knows nothing about may have redrawn anything.
            guard let redrawn = redrawnStates[later], !redrawn.contains(state) else { return nil }
            later -= 1
        }
        return acsVintage
    }

    /// The ACS edition for a district as drawn on the map, if any matches it.
    static func acsVintage(for boundary: MapBoundary) -> Int? {
        guard let congress = boundary.congress else { return nil }
        return acsVintage(state: boundary.state, congress: congress)
    }
}
