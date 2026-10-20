//
//  GoogleCivicAPIKey.swift
//  EagleEye
//
//  Resolves the Google Civic Information API key behind `VotingLocationService`
//  — the early-voting sites and ballot drop boxes shown in the home briefing
//  during an election window.
//
//  The API is free: create a project at https://console.cloud.google.com,
//  enable "Civic Information API", and create an API key under
//  APIs & Services → Credentials (no billing account required, 25,000 queries
//  a day). Add it to the gitignored `Secrets.plist` under `GoogleCivicAPIKey`
//  (or set the `GOOGLE_CIVIC_API_KEY` environment variable). Without a key the
//  voting-locations card simply never appears.
//
//  Note the key is the *only* part of this feature that Google gates — the
//  underlying data is collected from election officials by Democracy Works'
//  Voting Information Project, which is why coverage tracks official feeds
//  rather than Google's own records.
//

import Foundation

enum GoogleCivicAPIKey {
    static let placeholder = "YOUR_GOOGLE_CIVIC_API_KEY"

    /// Resolves the key from, in order: the `GOOGLE_CIVIC_API_KEY` environment
    /// variable, then a key drawn from the pool in the bundled `Secrets.plist`
    /// (`GoogleCivicAPIKey`) or the matching Info.plist entry. As with every
    /// other key here the plist value may be a single string or an array; an
    /// array spreads load across installs via `APIKeyPool`. Falls back to the
    /// placeholder.
    static var configured: String {
        if let env = ProcessInfo.processInfo.environment["GOOGLE_CIVIC_API_KEY"], !env.isEmpty {
            return env
        }
        let pool = APIKeyPool.keys(forKey: "GoogleCivicAPIKey", placeholder: placeholder)
        if let key = APIKeyPool.assignedKey(from: pool, persistenceKey: "apiKeyPool.googleCivic") {
            return key
        }
        return placeholder
    }

    /// Whether a real key (not the placeholder) is available.
    static var isConfigured: Bool {
        let key = configured
        return !key.isEmpty && key != placeholder
    }
}
