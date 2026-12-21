//
//  DistrictPopulationService.swift
//  EagleEye
//
//  Looks up a congressional district's total population from the Census
//  Bureau's free ACS 5-year estimates API (no API key required), mirroring
//  `CensusGeocoder`'s use of the same agency's free endpoints.
//

import Foundation

struct DistrictPopulationService {
    enum ServiceError: LocalizedError {
        case missingAPIKey
        case badResponse(Int)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "No Census API key configured."
            case .badResponse(let code):
                "The Census API returned HTTP \(code)."
            }
        }
    }

    var session: URLSession = NetworkingSession.shared

    /// Total population of a congressional district (Census table
    /// B01003_001E), or `nil` if the state has no FIPS code on file (the
    /// territories, whose delegates' districts aren't part of the ACS
    /// congressional-district geography) or the API has no matching row.
    ///
    /// `vintage` is the ACS 5-year edition to read, which has to be one
    /// tabulated on the same district lines as the map the district is drawn
    /// from (`CongressionalDistrictMap.acsVintage`): the same number is
    /// another area on another Congress's map.
    func population(state: String, district: Int, vintage: Int) async throws -> Int? {
        guard let fips = CensusStateFIPS.byPostalCode[state] else { return nil }
        // The Census Data API rejects keyless requests; without a key there is
        // nothing to fetch, so signal that distinctly from a request failure.
        guard CensusAPIKey.isConfigured else { throw ServiceError.missingAPIKey }
        let districtParam = String(format: "%02d", district)

        var components = URLComponents(string: "https://api.census.gov/data/\(vintage)/acs/acs5")!
        components.queryItems = [
            URLQueryItem(name: "get", value: "NAME,B01003_001E"),
            URLQueryItem(name: "for", value: "congressional district:\(districtParam)"),
            URLQueryItem(name: "in", value: "state:\(fips)"),
            URLQueryItem(name: "key", value: CensusAPIKey.configured),
        ]

        let (data, response) = try await session.data(from: components.url!)
        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }

        // The API returns a JSON array of rows, the first being the header
        // (["NAME", "B01003_001E", "state", "congressional district"]).
        let rows = try JSONDecoder().decode([[String]].self, from: data)
        guard rows.count > 1, let population = Int(rows[1][1]) else { return nil }
        return population
    }
}
