//
//  CensusGeocoder.swift
//  EagleEye
//
//  Maps a coordinate to its U.S. congressional district using the Census
//  Bureau's free map services: TIGERweb (https://tigerweb.geo.census.gov), with
//  its geocoder (https://geocoding.geo.census.gov) as the backup. No API key is
//  required.
//

import Foundation
import CoreLocation

/// Looks up the congressional district that contains a coordinate, on the map
/// of a given Congress.
struct CensusGeocoder {
    enum GeocoderError: LocalizedError {
        case badResponse(Int)

        var errorDescription: String? {
            switch self {
            case .badResponse(let code):
                "The Census geocoder returned HTTP \(code)."
            }
        }
    }

    var session: URLSession = NetworkingSession.shared

    /// How long to wait before each further attempt. Shortened in tests.
    var retryPauses: [Duration] = [.milliseconds(500), .seconds(2)]

    /// How long TIGERweb gets alone before the geocoder is asked as well.
    var backupDelay: Duration = .seconds(2)

    /// Returns the number of the district `coordinate` falls in on the map used
    /// by `congress`, or `nil` if that map can't be had or the point isn't in a
    /// district on it. At-large districts come back as `0`.
    ///
    /// Which Congress matters. The Census Bureau moves its "current" layer to
    /// the next Congress's map once that map has been voted on, weeks before
    /// those members take office, and a state that redrew its lines in between
    /// puts the same address in a different district. Pairing the new number
    /// with a sitting member names the wrong person. When "current" has moved
    /// on, the edition from the first year of the wanted Congress still has it.
    ///
    /// Two of the Bureau's services have these maps. TIGERweb is asked first,
    /// as it's usually the quicker. Either can stall: URLSession may try a
    /// server over HTTP/3 for about ten seconds before falling back. So if
    /// TIGERweb hasn't answered within `backupDelay` the geocoder is asked too,
    /// and the first to have the map wins, rather than waiting out every
    /// TIGERweb retry (24-36 s in the simulator, 2026-12-22).
    func congressionalDistrict(
        at coordinate: CLLocationCoordinate2D,
        congress: Int = CongressService.currentCongress
    ) async throws -> Int? {
        let firstYear = CongressService.firstYear(ofCongress: congress)
        return try await withThrowingTaskGroup(of: Result<DistrictLayer?, Error>.self) { group in
            group.addTask {
                do {
                    return .success(try await firstLayer(
                        of: congress, in: ["tigerWMS_Current", "tigerWMS_ACS\(firstYear)"]
                    ) {
                        try await tigerwebLayer(at: coordinate, service: $0, congress: congress)
                    })
                } catch { return .failure(error) }
            }
            group.addTask {
                do {
                    try await Task.sleep(for: backupDelay)
                    return .success(try await firstLayer(
                        of: congress, in: ["Current_Current", "ACS\(firstYear)_Current"]
                    ) {
                        try await geocoderLayer(at: coordinate, vintage: $0)
                    })
                } catch { return .failure(error) }
            }
            defer { group.cancelAll() }
            var failure: Error?
            for try await result in group {
                switch result {
                case .success(let layer): if let layer { return layer.district }
                case .failure(let error): failure = error
                }
            }
            if let failure { throw failure }
            return nil
        }
    }

    /// Asks every edition at once and takes the first that has `congress`'s map,
    /// rather than sit through one that's stuck. `nil` when none of them does;
    /// throws when one that might have couldn't be reached.
    private func firstLayer(
        of congress: Int, in editions: [String],
        lookup: @escaping @Sendable (String) async throws -> DistrictLayer?
    ) async throws -> DistrictLayer? {
        try await withThrowingTaskGroup(of: Result<DistrictLayer?, Error>.self) { group in
            for edition in editions {
                group.addTask {
                    do { return .success(try await lookup(edition)) } catch { return .failure(error) }
                }
            }
            defer { group.cancelAll() }
            var failure: Error?
            for try await result in group {
                switch result {
                case .success(let layer):
                    if let layer, layer.congress == congress { return layer }
                case .failure(let error):
                    failure = error
                }
            }
            if let failure { throw failure }
            return nil
        }
    }

    // MARK: - TIGERweb

    /// The district at `coordinate` on one TIGERweb service's map, or `nil` if
    /// that service's map is for another Congress. The layer is found by name
    /// because its number differs between editions.
    private func tigerwebLayer(
        at coordinate: CLLocationCoordinate2D, service: String, congress: Int
    ) async throws -> DistrictLayer? {
        let base = "https://tigerweb.geo.census.gov/arcgis/rest/services/TIGERweb/\(service)/MapServer"
        let index = try await fetchRetrying(TIGERwebIndex.self, url(base, ["f": "json"]))
        guard let id = index.layers.first(where: {
            DistrictLayer.congress(fromName: $0.name) == congress && $0.name.hasSuffix("Congressional Districts")
        })?.id else { return nil }

        let found = try await fetchRetrying(TIGERwebFeatures.self, url("\(base)/\(id)/query", [
            "geometry": "\(coordinate.longitude),\(coordinate.latitude)",
            "geometryType": "esriGeometryPoint",
            "inSR": "4326",
            "spatialRel": "esriSpatialRelIntersects",
            "outFields": "BASENAME,NAME",
            "returnGeometry": "false",
            "f": "json",
        ]))
        return DistrictLayer(congress: congress, district: found.features.first?.attributes.districtNumber)
    }

    // MARK: - Geocoder

    private func geocoderLayer(at coordinate: CLLocationCoordinate2D, vintage: String) async throws -> DistrictLayer? {
        let address = url("https://geocoding.geo.census.gov/geocoder/geographies/coordinates", [
            "x": String(coordinate.longitude),
            "y": String(coordinate.latitude),
            "benchmark": "Public_AR_Current",
            "vintage": vintage,
            "format": "json",
        ])
        // One patient attempt: long enough for the fallback from HTTP/3, which
        // starting over would only put back to the beginning.
        return try await fetch(GeographiesResponse.self, address, timeout: .seconds(20)).districtLayer
    }

    // MARK: - Requests

    private func url(_ address: String, _ query: KeyValuePairs<String, String>) -> URL {
        var components = URLComponents(string: address)!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.url!
    }

    /// Tries again after a dropped or stalled request. Worth it: without an
    /// answer the user's House member can't be shown at all. A 4xx is an
    /// answer, and won't change.
    private func fetchRetrying<T: Decodable & Sendable>(_ type: T.Type, _ url: URL) async throws -> T {
        for pause in retryPauses {
            do {
                return try await fetch(type, url, timeout: .seconds(8))
            } catch GeocoderError.badResponse(let code) where 400..<500 ~= code {
                throw GeocoderError.badResponse(code)
            } catch {
                try await Task.sleep(for: pause)
            }
        }
        return try await fetch(type, url, timeout: .seconds(8))
    }

    /// One attempt, abandoned after `timeout`. The session's own timeout doesn't
    /// cover a connection that never opens: `waitsForConnectivity` lets that
    /// wait the full 30 seconds.
    private func fetch<T: Decodable & Sendable>(_ type: T.Type, _ url: URL, timeout: Duration) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await load(type, url) }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let response = try await group.next() else { throw URLError(.unknown) }
            return response
        }
    }

    private func load<T: Decodable>(_ type: T.Type, _ url: URL) async throws -> T {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw GeocoderError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw GeocoderError.badResponse(http.statusCode)
        }
        return try JSONDecoder().decode(type, from: data)
    }
}

// MARK: - Wire format

/// The congressional-district layer of a response: which Congress's map it is,
/// and the district on it the point falls in.
private struct DistrictLayer: Sendable {
    let congress: Int
    let district: Int?

    /// 119 from "119th Congressional Districts".
    static func congress(fromName name: String) -> Int? {
        guard name.localizedCaseInsensitiveContains("Congressional District") else { return nil }
        return Int(name.prefix(while: \.isNumber))
    }
}

/// How both services describe a district.
private struct DistrictArea: Decodable, Sendable {
    let basename: String?
    let name: String?

    enum CodingKeys: String, CodingKey {
        case basename = "BASENAME"
        case name = "NAME"
    }

    var districtNumber: Int? {
        // The basename is the bare district number ("12").
        if let basename, let number = Int(basename) { return number }
        // A state's only seat, or a delegate's, has no number: it reads
        // "Congressional District (at Large)".
        if name?.localizedCaseInsensitiveContains("at large") == true { return 0 }
        // Fall back to parsing the trailing number out of the full name.
        return name?.split(separator: " ").last.flatMap { Int($0) }
    }
}

/// A TIGERweb service's list of map layers.
private struct TIGERwebIndex: Decodable, Sendable {
    let layers: [Layer]

    struct Layer: Decodable, Sendable {
        let id: Int
        let name: String
    }
}

/// The areas a TIGERweb query found. An error arrives as a 200 without
/// `features`, which fails to decode, as it should.
private struct TIGERwebFeatures: Decodable, Sendable {
    let features: [Feature]

    struct Feature: Decodable, Sendable {
        let attributes: DistrictArea
    }
}

/// The relevant slice of a Census "geographies/coordinates" response.
private struct GeographiesResponse: Decodable, Sendable {
    let result: ResultBody

    struct ResultBody: Decodable, Sendable {
        /// Each key is a geography layer name; the value is the matching areas.
        let geographies: [String: [DistrictArea]]
    }

    var districtLayer: DistrictLayer? {
        for (name, areas) in result.geographies {
            if let congress = DistrictLayer.congress(fromName: name) {
                return DistrictLayer(congress: congress, district: areas.first?.districtNumber)
            }
        }
        return nil
    }
}
