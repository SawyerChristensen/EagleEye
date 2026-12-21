//
//  DistrictDemographicsDirectory.swift
//  EagleEye
//
//  A small on-disk cache in front of `DistrictDemographicsService`, so
//  reopening a district's detail sheet doesn't refetch its demographics from
//  the Census API every time — the underlying estimates only update once a
//  year. Mirrors `DistrictIndustryDirectory`, keyed by state and district.
//

import Foundation
import Observation

@MainActor
@Observable
final class DistrictDemographicsDirectory {
    private var cache: [String: DistrictDemographics]
    private let service: DistrictDemographicsService

    /// Set once a fetch fails specifically because no Census API key is
    /// configured in this build, so the map sheet can say so rather than
    /// leaving the section blank as though the district had no data.
    private(set) var isNotConfigured = false

    init(service: DistrictDemographicsService = DistrictDemographicsService()) {
        self.service = service
        self.cache = Self.loadCache()
    }

    /// The cached demographics for a district, if already fetched this app
    /// session or a previous one.
    func cachedDemographics(for boundary: MapBoundary) -> DistrictDemographics? {
        key(for: boundary).flatMap { cache[$0] }
    }

    /// Fetches and caches a district's demographics, if not already on file.
    /// Leaves the cache untouched on failure (e.g. offline, or a territory
    /// with no ACS congressional-district data).
    func loadIfNeeded(for boundary: MapBoundary) async {
        guard let vintage = CongressionalDistrictMap.acsVintage(for: boundary),
              let key = key(for: boundary), cache[key] == nil else { return }
        do {
            guard let demographics = try await service.demographics(
                state: boundary.state, district: boundary.district ?? 0, vintage: vintage
            ) else { return }
            cache[key] = demographics
            Self.saveCache(cache)
        } catch DistrictDemographicsService.ServiceError.missingAPIKey {
            isNotConfigured = true
        } catch {
            // Request failure (offline, transient API error): leave the cache
            // untouched and retry next time the sheet opens.
        }
    }

    /// Figures are filed under the ACS edition they come from as well as the
    /// district number, which names another area on another edition's lines.
    /// `nil` when no edition matches the lines the district is drawn with.
    private func key(for boundary: MapBoundary) -> String? {
        guard let vintage = CongressionalDistrictMap.acsVintage(for: boundary) else { return nil }
        return "\(vintage)-\(boundary.state)-\(boundary.district ?? 0)"
    }

    // MARK: - Cache

    private static let cacheKey = "cachedDistrictDemographicsByEdition"
    /// Figures from the 2022 edition, on the 118th Congress's lines, filed by
    /// district number alone. Dropped rather than mislabelled.
    private static let legacyCacheKey = "cachedDistrictDemographics"

    private static func saveCache(_ cache: [String: DistrictDemographics]) {
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    private static func loadCache() -> [String: DistrictDemographics] {
        UserDefaults.standard.removeObject(forKey: legacyCacheKey)
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let cache = try? JSONDecoder().decode([String: DistrictDemographics].self, from: data)
        else { return [:] }
        return cache
    }
}
