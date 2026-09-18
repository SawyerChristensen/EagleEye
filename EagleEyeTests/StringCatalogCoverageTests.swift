//
//  StringCatalogCoverageTests.swift
//  EagleEyeTests
//
//  Locale-coverage guardrail for the two String Catalogs. Every country
//  pass so far has hand-added a `stringUnit` for its new locale to every
//  key; nothing stopped a pass from *missing* a key and shipping a
//  half-translated locale. This test reads `EagleEye/Localizable.xcstrings`
//  and `EagleEye/InfoPlist.xcstrings` from source (the catalogs are
//  compiled away in the test bundle) and fails when any translatable key
//  lacks a `stringUnit` for one of the shipped locales, so a future
//  regression fails loudly with the exact key/locale pairs to back-fill.
//  Keys marked `"shouldTranslate": false` are exempt.
//

import Testing
import Foundation

struct StringCatalogCoverageTests {

    /// Locales the app ships UI translations for (see `knownRegions` in
    /// `project.pbxproj`). English is the source language and is not
    /// checked.
    static let shippedLocales = ["de", "es", "fr", "fr-CA", "nb", "nl", "pt-BR", "sv"]

    @Test func localizableCatalogCoversEveryShippedLocale() throws {
        try Self.assertFullCoverage(of: "Localizable.xcstrings")
    }

    @Test func infoPlistCatalogCoversEveryShippedLocale() throws {
        try Self.assertFullCoverage(of: "InfoPlist.xcstrings")
    }

    /// The widget extension has its own bundle, so its own catalog: strings
    /// it shows (including the shared `Bill` status labels) resolve there, not
    /// in the app's.
    @Test func widgetCatalogCoversEveryShippedLocale() throws {
        try Self.assertFullCoverage(of: "Localizable.xcstrings", in: "EagleEyeWidget")
    }

    // MARK: - Helpers

    /// Parse the named catalog from the repo's `EagleEye/` folder and
    /// assert every translatable key carries a translation for all
    /// `shippedLocales`.
    static func assertFullCoverage(
        of catalogName: String,
        in folder: String = "EagleEye",
        file: StaticString = #filePath
    ) throws {
        let url = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()   // EagleEyeTests/
            .deletingLastPathComponent()   // repo root
            .appendingPathComponent(folder)
            .appendingPathComponent(catalogName)

        let data = try Data(contentsOf: url)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let strings = try #require(
            root?["strings"] as? [String: Any],
            "\(catalogName) has no top-level \"strings\" object"
        )

        var gaps: [String] = []
        for (key, raw) in strings {
            guard let entry = raw as? [String: Any] else { continue }
            // A key explicitly opted out of translation needs no coverage.
            if entry["shouldTranslate"] as? Bool == false { continue }

            let localizations = entry["localizations"] as? [String: Any] ?? [:]
            for locale in shippedLocales where !isCovered(localizations[locale]) {
                gaps.append("  \(locale) — \"\(key)\"")
            }
        }

        #expect(
            gaps.isEmpty,
            """
            \(catalogName): \(gaps.count) translatable key/locale pair(s) lack a stringUnit. \
            A country pass must not regress locale coverage — back-fill these:
            \(gaps.sorted().joined(separator: "\n"))
            """
        )
    }

    /// A locale is covered when its localization carries either a
    /// `stringUnit` with a string `value` or a `variations` block
    /// (plural / device variants).
    static func isCovered(_ localization: Any?) -> Bool {
        guard let localization = localization as? [String: Any] else { return false }
        if let unit = localization["stringUnit"] as? [String: Any], unit["value"] is String {
            return true
        }
        return localization["variations"] != nil
    }
}
