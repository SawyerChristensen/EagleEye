//
//  DistrictIndustryDirectory.swift
//  EagleEye
//
//  A small on-disk cache in front of `DistrictIndustryService`, so reopening
//  a district's detail sheet doesn't refetch its top industries from the
//  Census API every time — the underlying estimates only update once a year.
//

import Foundation
import Observation

@MainActor
@Observable
final class DistrictIndustryDirectory {
    private var cache: [String: [IndustryShare]]
    private let service: DistrictIndustryService

    /// Set once a fetch fails specifically because no Census API key is
    /// configured in this build, so the map sheet can say so rather than
    /// leaving the section blank as though the district had no data.
    private(set) var isNotConfigured = false

    init(service: DistrictIndustryService = DistrictIndustryService()) {
        self.service = service
        self.cache = Self.loadCache()
    }

    /// The cached top industries for a district, if it's already been
    /// fetched this app session or a previous one.
    func cachedTopIndustries(for boundary: MapBoundary) -> [IndustryShare]? {
        key(for: boundary).flatMap { cache[$0] }
    }

    /// Fetches and caches a district's top industries, if not already on
    /// file. Leaves the cache untouched on failure (e.g. offline, or a
    /// territory with no ACS congressional-district data).
    func loadIfNeeded(for boundary: MapBoundary) async {
        guard let vintage = CongressionalDistrictMap.acsVintage(for: boundary),
              let key = key(for: boundary), cache[key] == nil else { return }
        do {
            guard let industries = try await service.topIndustries(
                state: boundary.state, district: boundary.district ?? 0, vintage: vintage
            ) else { return }
            cache[key] = industries
            Self.saveCache(cache)
        } catch DistrictIndustryService.ServiceError.missingAPIKey {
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

    private static let cacheKey = "cachedDistrictIndustriesByEdition"
    /// Figures from the 2022 edition, on the 118th Congress's lines, filed by
    /// district number alone. Dropped rather than mislabelled.
    private static let legacyCacheKey = "cachedDistrictIndustriesV2"

    private static func saveCache(_ cache: [String: [IndustryShare]]) {
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    private static func loadCache() -> [String: [IndustryShare]] {
        UserDefaults.standard.removeObject(forKey: legacyCacheKey)
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let cache = try? JSONDecoder().decode([String: [IndustryShare]].self, from: data)
        else { return [:] }
        return cache
    }
}
